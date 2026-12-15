/// App version embedded by the release workflow.
///
/// Keep the fallback aligned with the development version in pubspec.yaml.
const String appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '0.0.1',
);
