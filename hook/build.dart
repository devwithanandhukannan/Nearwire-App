import 'package:hooks/hooks.dart';
import 'package:native_toolchain_rust/native_toolchain_rust.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    await const RustBuilder(
      assetName: 'engine.dart',
      // Must match the Xcode project. Without it the C parts are built for the
      // newest iOS and linked for iOS 10, which fails. Other targets ignore it.
      extraCargoEnvironmentVariables: {'IPHONEOS_DEPLOYMENT_TARGET': '15.0'},
    ).run(input: input, output: output);
    // A new engine revision is only a change in these two files. Without
    // them, Flutter reuses the library it built for the old revision.
    output.dependencies.addAll([
      input.packageRoot.resolve('rust/Cargo.toml'),
      input.packageRoot.resolve('rust/Cargo.lock'),
    ]);
  });
}
