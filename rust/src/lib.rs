//! The app's view of the Nearwire engine: commands go in as JSON, and results
//! and questions come out as JSON events that the app polls.

use std::collections::{BTreeMap, HashMap, VecDeque};
use std::ffi::{CStr, CString, c_char};
use std::fs::File;
use std::net::{IpAddr, SocketAddr, UdpSocket};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc;
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Duration;

use nearwire_core::send::Controller;
use nearwire_core::source::Input;
use nearwire_core::{
    Config, Engine, Event, Fingerprint, Receiver, Request, State, Target, Ticket, Ui, discovery,
};
use serde_json::{Value, json};

const ANSWER_TIMEOUT: Duration = Duration::from_secs(5 * 60);

/// Events waiting for the app, and questions waiting for an answer.
#[derive(Default)]
struct Bridge {
    events: Mutex<VecDeque<Value>>,
    questions: Mutex<HashMap<u64, mpsc::Sender<bool>>>,
    next: AtomicU64,
}

impl Bridge {
    fn push(&self, event: Value) {
        self.events.lock().expect("lock").push_back(event);
    }

    /// Blocks until the user answers. No answer means no.
    fn ask(&self, mut question: Value) -> bool {
        let id = self.next.fetch_add(1, Ordering::Relaxed);
        let (answer, wait) = mpsc::channel();
        self.questions.lock().expect("lock").insert(id, answer);
        question["id"] = json!(id);
        self.push(question);
        let yes = wait.recv_timeout(ANSWER_TIMEOUT).unwrap_or(false);
        self.questions.lock().expect("lock").remove(&id);
        self.push(json!({"type": "answered", "id": id}));
        yes
    }
}

impl Ui for Bridge {
    fn approve(&self, request: &Request<'_>) -> bool {
        let files: Vec<_> = request
            .files
            .iter()
            .take(20)
            .map(|f| json!({"path": f.path, "size": f.size}))
            .collect();
        self.ask(json!({
            "type": "approve",
            "peer": request.peer,
            "files": files,
            "count": request.files.len(),
            "total": request.total,
        }))
    }

    fn confirm_code(&self, peer: &str, code: u32) -> bool {
        self.ask(json!({"type": "code", "peer": peer, "code": format!("{code:06}")}))
    }

    fn event(&self, event: Event) {
        if let Some(json) = describe(event) {
            self.push(json);
        }
    }
}

fn name_of(state: State) -> &'static str {
    match state {
        State::Ready => "ready",
        State::Sending => "sending",
        State::Paused => "paused",
        State::Completed => "completed",
        State::Cancelled => "cancelled",
    }
}

struct App {
    runtime: tokio::runtime::Runtime,
    bridge: Arc<Bridge>,
    /// Replaced when the user changes their name; the identity stays.
    engine: Mutex<Engine>,
    home: PathBuf,
    avatar: Mutex<Option<u8>>,
    receiver: Mutex<Option<(Receiver, Option<discovery::Advertisement>)>>,
    /// Transfers this device is sending, by the number the app was given.
    sending: Arc<Mutex<HashMap<u64, Controller>>>,
    /// Every address each device announced, from the last search that saw it.
    /// The app shows one; connecting tries them all.
    seen: Arc<Mutex<HashMap<Fingerprint, Vec<SocketAddr>>>>,
    jobs: AtomicU64,
}

/// Reports one outgoing transfer's events under its own number. The engine's
/// transfer id is made from the files, so two devices sent the same files
/// would otherwise look like one transfer.
struct Tagged {
    job: u64,
    bridge: Arc<Bridge>,
}

impl Ui for Tagged {
    fn approve(&self, request: &Request<'_>) -> bool {
        self.bridge.approve(request)
    }

    fn confirm_code(&self, peer: &str, code: u32) -> bool {
        self.bridge.confirm_code(peer, code)
    }

    fn event(&self, event: Event) {
        if let Some(mut json) = describe(event) {
            json["job"] = json!(self.job);
            self.bridge.push(json);
        }
    }
}

fn hex(id: &[u8]) -> String {
    id.iter().map(|b| format!("{b:02x}")).collect()
}

fn describe(event: Event) -> Option<Value> {
    Some(match event {
        Event::State { transfer, state } => {
            json!({"type": "state", "id": hex(&transfer), "state": name_of(state)})
        }
        Event::Progress {
            transfer,
            done,
            total,
        } => json!({"type": "progress", "id": hex(&transfer), "done": done, "total": total}),
        Event::FileSaved { transfer, path } => {
            json!({"type": "saved", "id": hex(&transfer), "path": path})
        }
        Event::Paired { name } => json!({"type": "paired", "name": name}),
        Event::Problem { message } => json!({"type": "problem", "message": message}),
        Event::Connections { .. } => return None,
    })
}

static APP: OnceLock<App> = OnceLock::new();

/// The address this machine uses on the LAN. No packet is sent.
fn lan_ip() -> Option<IpAddr> {
    let socket = UdpSocket::bind("0.0.0.0:0").ok()?;
    socket.connect("192.0.2.1:9").ok()?;
    Some(socket.local_addr().ok()?.ip())
}

/// `addr`, then the rest of `all`.
fn first(addr: SocketAddr, all: &[SocketAddr]) -> Vec<SocketAddr> {
    let rest = all.iter().copied().filter(|a| *a != addr);
    std::iter::once(addr).chain(rest).collect()
}

fn text<'a>(command: &'a Value, key: &str) -> Result<&'a str, String> {
    command[key]
        .as_str()
        .ok_or_else(|| format!("missing {key}"))
}

/// Files Android opened for the app, by the path the app knows them by.
static HELD: Mutex<BTreeMap<String, (String, Arc<File>)>> = Mutex::new(BTreeMap::new());

/// Takes over an open file. The same file chosen twice is held once.
#[cfg(unix)]
fn hold(fd: i32, name: &str) -> Result<Value, String> {
    use std::os::fd::{FromRawFd, OwnedFd};
    use std::os::unix::fs::MetadataExt;
    if fd < 0 {
        return Err("not an open file".into());
    }
    // SAFETY: Android detached this descriptor for us, so nothing else owns it.
    let file = File::from(unsafe { OwnedFd::from_raw_fd(fd) });
    let meta = file.metadata().map_err(|e| e.to_string())?;
    let path = format!("held:{}-{}/{name}", meta.dev(), meta.ino());
    HELD.lock()
        .expect("lock")
        .insert(path.clone(), (name.into(), Arc::new(file)));
    Ok(json!({"path": path, "bytes": meta.len()}))
}

#[cfg(not(unix))]
fn hold(_fd: i32, _name: &str) -> Result<Value, String> {
    Err("not available on this system".into())
}

fn files(command: &Value) -> Result<Vec<Input>, String> {
    let held = HELD.lock().expect("lock");
    command["files"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|v| v.as_str())
        .map(|path| match held.get(path) {
            Some((name, file)) => Ok(Input::Open {
                name: name.clone(),
                file: file.clone(),
            }),
            None if path.starts_with("held:") => Err("choose the files again".into()),
            None => Ok(Input::Path(path.into())),
        })
        .collect()
}

fn avatar_of(command: &Value) -> Option<u8> {
    command["avatar"]
        .as_u64()
        .and_then(|a| u8::try_from(a).ok())
}

fn new_engine(home: &Path, name: &str, ui: Arc<dyn Ui>) -> Result<Engine, String> {
    Engine::new(home, name, ui, Config::default()).map_err(|e| e.to_string())
}

fn start(command: &Value) -> Result<Value, String> {
    if APP.get().is_none() {
        let bridge = Arc::new(Bridge::default());
        let home = PathBuf::from(text(command, "home")?);
        let engine = new_engine(&home, text(command, "name")?, bridge.clone())?;
        let runtime = tokio::runtime::Runtime::new().map_err(|e| e.to_string())?;
        let _ = APP.set(App {
            runtime,
            bridge,
            engine: Mutex::new(engine),
            home,
            avatar: Mutex::new(avatar_of(command)),
            receiver: Mutex::new(None),
            sending: Arc::default(),
            seen: Arc::default(),
            jobs: AtomicU64::new(1),
        });
    }
    let app = APP.get().ok_or("not started")?;
    let name = app.engine.lock().expect("lock").identity().name.clone();
    Ok(json!({"name": name}))
}

fn run(command: &Value) -> Result<Value, String> {
    let kind = text(command, "cmd")?;
    if kind == "start" {
        return start(command);
    }
    let app = APP.get().ok_or("not started")?;
    let engine = app.engine.lock().expect("lock").clone();
    let bridge = app.bridge.clone();
    let fail = |e: nearwire_core::Error| e.to_string();
    match kind {
        "receive" => {
            let mut slot = app.receiver.lock().expect("lock");
            *slot = None;
            let dir = PathBuf::from(text(command, "dir")?);
            // Fall back to any free port if the usual one is taken.
            let listen = |port| {
                app.runtime
                    .block_on(engine.receive(SocketAddr::from(([0, 0, 0, 0], port)), &dir))
            };
            let receiver = listen(47100).or_else(|_| listen(0)).map_err(fail)?;
            let port = receiver.local_addr().port();
            let identity = engine.identity();
            let advertisement = discovery::advertise_with_avatar(
                &identity.name,
                identity.fingerprint(),
                port,
                *app.avatar.lock().expect("lock"),
            )
            .inspect_err(|e| bridge.push(json!({"type": "problem", "message": e.to_string()})))
            .ok();
            let ip = lan_ip().unwrap_or(IpAddr::from([127, 0, 0, 1]));
            *slot = Some((receiver, advertisement));
            Ok(json!({"address": SocketAddr::new(ip, port).to_string()}))
        }
        // The caller starts receiving again to announce the new name.
        "profile" => {
            if !app.sending.lock().expect("lock").is_empty() {
                return Err("wait for the transfer to finish".into());
            }
            let renamed = new_engine(&app.home, text(command, "name")?, bridge)?;
            let name = renamed.identity().name.clone();
            *app.receiver.lock().expect("lock") = None;
            *app.avatar.lock().expect("lock") = avatar_of(command);
            *app.engine.lock().expect("lock") = renamed;
            Ok(json!({"name": name}))
        }
        "space" => {
            let dir = Path::new(text(command, "dir")?);
            let free = nearwire_core::fsutil::free_space(dir).map_err(|e| e.to_string())?;
            // The size of the disk only shapes a picture, so 0 will do if the
            // system will not say.
            let total = fs4::total_space(dir).unwrap_or(0);
            Ok(json!({"free": free, "total": total}))
        }
        "stop" => {
            *app.receiver.lock().expect("lock") = None;
            Ok(json!({}))
        }
        "ticket" => {
            let slot = app.receiver.lock().expect("lock");
            let (receiver, _) = slot.as_ref().ok_or("turn on receiving first")?;
            let ip = lan_ip().ok_or("not connected to a network")?;
            Ok(json!({"ticket": receiver.ticket(ip).encode()}))
        }
        "discover" => {
            let own = engine.identity().fingerprint();
            let seen = app.seen.clone();
            std::thread::spawn(move || {
                let paired: Vec<Fingerprint> = engine
                    .peers()
                    .all()
                    .map(|p| p.into_values().collect())
                    .unwrap_or_default();
                match discovery::browse(Duration::from_secs(2)) {
                    Ok(found) => {
                        seen.lock().expect("lock").extend(
                            found
                                .iter()
                                .map(|f| (f.fingerprint, [&[f.addr], &f.others[..]].concat())),
                        );
                        let list: Vec<_> = found
                            .iter()
                            .filter(|f| f.fingerprint != own)
                            .map(|f| {
                                json!({
                                    "name": f.name,
                                    "address": f.addr.to_string(),
                                    "fingerprint": f.fingerprint.to_hex(),
                                    "avatar": f.avatar,
                                    "paired": paired.contains(&f.fingerprint),
                                })
                            })
                            .collect();
                        bridge.push(json!({"type": "found", "devices": list}));
                    }
                    Err(e) => bridge.push(json!({"type": "problem", "message": e.to_string()})),
                }
            });
            Ok(json!({}))
        }
        "hold" => {
            let fd = command["fd"].as_i64().and_then(|n| i32::try_from(n).ok());
            hold(fd.ok_or("missing fd")?, text(command, "name")?)
        }
        "release" => {
            HELD.lock().expect("lock").remove(text(command, "path")?);
            Ok(json!({}))
        }
        "peers" => {
            let peers: Vec<_> = engine
                .peers()
                .all()
                .map_err(fail)?
                .into_iter()
                .map(|(name, fp)| json!({"name": name, "fingerprint": fp.to_hex()}))
                .collect();
            Ok(json!({"peers": peers}))
        }
        "forget" => {
            engine
                .peers()
                .remove(text(command, "name")?)
                .map_err(fail)?;
            Ok(json!({}))
        }
        "pair" => {
            let addr: SocketAddr = text(command, "address")?
                .parse()
                .map_err(|_| "enter the address as IP:port")?;
            let addrs = app
                .seen
                .lock()
                .expect("lock")
                .values()
                .find(|all| all.contains(&addr))
                .map_or(vec![addr], |all| first(addr, all));
            app.runtime.spawn(async move {
                if let Err(e) = engine.pair_any(&addrs).await {
                    bridge.push(json!({"type": "failed", "message": e.to_string()}));
                }
            });
            Ok(json!({}))
        }
        "send" => {
            let inputs = files(command)?;
            let ticket = command["ticket"]
                .as_str()
                .map(|t| Ticket::parse(t.trim()))
                .transpose()
                .map_err(fail)?;
            let fingerprint = match &ticket {
                Some(t) => t.fingerprint,
                None => {
                    Fingerprint::from_hex(text(command, "fingerprint")?).ok_or("unknown device")?
                }
            };
            let known: Option<SocketAddr> =
                command["address"].as_str().and_then(|a| a.parse().ok());
            let seen = app.seen.lock().expect("lock").get(&fingerprint).cloned();
            let sending = app.sending.clone();
            let job = app.jobs.fetch_add(1, Ordering::Relaxed);
            let tagged = Arc::new(Tagged {
                job,
                bridge: bridge.clone(),
            });
            let engine = new_engine(&app.home, &engine.identity().name, tagged)?;
            app.runtime.spawn(async move {
                let result: Result<State, String> = async {
                    let addrs = match (&ticket, known) {
                        (Some(ticket), _) => {
                            if !engine.peers().contains(fingerprint).map_err(fail)? {
                                engine.pair_with_ticket(ticket).await.map_err(fail)?;
                            }
                            first(ticket.addr, &seen.unwrap_or_default())
                        }
                        (None, Some(addr)) => first(addr, &seen.unwrap_or_default()),
                        (None, None) => {
                            let found = tokio::task::spawn_blocking(|| {
                                discovery::browse(Duration::from_secs(2))
                            })
                            .await
                            .map_err(|e| e.to_string())?
                            .map_err(fail)?
                            .into_iter()
                            .find(|f| f.fingerprint == fingerprint)
                            .ok_or("device not found: is it receiving, on the same network?")?;
                            first(found.addr, &found.others)
                        }
                    };
                    let target = Target {
                        addr: addrs[0],
                        others: addrs[1..].to_vec(),
                        fingerprint,
                    };
                    let transfer = engine.send_inputs(target, &inputs).map_err(fail)?;
                    sending
                        .lock()
                        .expect("lock")
                        .insert(job, transfer.controller());
                    transfer.wait().await.map_err(fail)
                }
                .await;
                sending.lock().expect("lock").remove(&job);
                bridge.push(match result {
                    Ok(state) => json!({"type": "sent", "job": job, "state": name_of(state)}),
                    Err(message) => json!({"type": "failed", "job": job, "message": message}),
                });
            });
            Ok(json!({"job": job}))
        }
        // With a job number, that outgoing transfer. Without one, everything
        // being received.
        "cancel" => {
            match command["job"].as_u64() {
                Some(job) => {
                    if let Some(sending) = app.sending.lock().expect("lock").get(&job) {
                        sending.cancel();
                    }
                }
                None => {
                    if let Some((receiver, _)) = app.receiver.lock().expect("lock").as_ref() {
                        receiver.cancel_active();
                    }
                }
            }
            Ok(json!({}))
        }
        "pause" | "resume" => {
            let job = command["job"].as_u64().ok_or("missing job")?;
            if let Some(sending) = app.sending.lock().expect("lock").get(&job) {
                if kind == "pause" {
                    sending.pause();
                } else {
                    sending.resume();
                }
            }
            Ok(json!({}))
        }
        "answer" => {
            let id = command["id"].as_u64().ok_or("missing id")?;
            if let Some(waiting) = bridge.questions.lock().expect("lock").remove(&id) {
                let _ = waiting.send(command["yes"].as_bool().unwrap_or(false));
            }
            Ok(json!({}))
        }
        _ => Err(format!("unknown command {kind}")),
    }
}

fn give(value: Value) -> *mut c_char {
    CString::new(value.to_string())
        .unwrap_or_default()
        .into_raw()
}

/// Runs one command and returns its result, or `{"error": …}`.
///
/// # Safety
/// `command` must be a NUL-terminated string. Free the result with
/// [`nw_free`].
#[unsafe(no_mangle)]
pub unsafe extern "C" fn nw_command(command: *const c_char) -> *mut c_char {
    // SAFETY: guaranteed by the caller.
    let command = unsafe { CStr::from_ptr(command) }.to_string_lossy();
    let result = serde_json::from_str(&command)
        .map_err(|e| e.to_string())
        .and_then(|c| run(&c));
    give(result.unwrap_or_else(|e| json!({"error": e})))
}

/// The oldest unread event, or null. Never blocks.
#[unsafe(no_mangle)]
pub extern "C" fn nw_event() -> *mut c_char {
    APP.get()
        .and_then(|app| app.bridge.events.lock().expect("lock").pop_front())
        .map_or(std::ptr::null_mut(), give)
}

/// # Safety
/// `text` must come from [`nw_command`] or [`nw_event`] and be freed once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn nw_free(text: *mut c_char) {
    // SAFETY: guaranteed by the caller.
    drop(unsafe { CString::from_raw(text) });
}
