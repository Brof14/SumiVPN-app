/// App version embedded by the release workflow.
///
/// Keep the fallback aligned with the development version in pubspec.yaml.
const String appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.9.16',
);

/// Build number embedded by the release workflow.
const String appBuild = String.fromEnvironment(
  'APP_BUILD',
  defaultValue: '2344',
);

const String appVersionLabel = '$appVersion+$appBuild';
