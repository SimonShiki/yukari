/// The release channel embedded at build time via `--dart-define=APP_CHANNEL`.
///
/// The release workflow sets `stable` for published releases and `canary` for
/// manual canary builds. Local builds default to `dev`, so the automatic
/// updater stays quiet during development.
const appChannel = String.fromEnvironment('APP_CHANNEL', defaultValue: 'dev');

/// Whether [channel] represents an official stable release build.
bool isStableChannel(String channel) => channel == 'stable';

/// Whether this running build is an official stable release build.
bool get isStableReleaseBuild => isStableChannel(appChannel);
