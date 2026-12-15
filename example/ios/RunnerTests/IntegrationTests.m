@import XCTest;
@import integration_test;

// XCTest runs each Dart test of integration_test/ as one XCTest test.
// This class waits for the Dart test results. If the app does not run the integration test, it does not stop.
// Before you run this class, build the app with the integration test:
// flutter build ios --config-only --simulator --debug -t integration_test/plugin_integration_test.dart
// To run only the unit tests, use -skip-testing:RunnerTests/IntegrationTests.
INTEGRATION_TEST_IOS_RUNNER(IntegrationTests)
