// ProvidersManager.test.qml - tests the provider selection singleton and the facade it exposes to the host.
import "../../../../../../src/Plugin/QML" as Plugin
import QtQuick
import QtTest

TestCase {
    // The active provider's author tools normalize authors and plan endpoints through the manager facade.
    function test_adapterKeepsAuthorNormalizationAndEndpointPlanning() {
        let subjectApiUrl = "https://api.github.com/repos/owner/repository/pulls/42";
        compare(Plugin.ProvidersManager.activeAuthorTools.apiUrlFromWebUrl("https://github.com/owner/repository/pull/42"), subjectApiUrl);
        compare(Plugin.ProvidersManager.activeAuthorTools.buildAuthorFetchUrls(subjectApiUrl, "PullRequest", false).length, 1);
        compare(Plugin.ProvidersManager.activeAuthorTools.authorKey(" ALICE ", "", ""), "alice");
        let authors = Plugin.ProvidersManager.activeAuthorTools.mergeAuthorLists([{
            "login": "Alice",
            "type": "User"
        }], [{
            "login": "Bob",
            "type": "User"
        }, {
            "login": "alice",
            "type": "User"
        }]);
        compare(authors.length, 2);
        compare(authors[0].login, "Alice");
        compare(authors[1].login, "Bob");
    }

    function test_githubProviderIsActiveThroughTheManager() {
        let manager = Plugin.ProvidersManager;
        compare(manager.loadErrors.length, 0);
        compare(manager.activeProperties.providerId, "github");
        compare(manager.activeProperties.credentialKey, "github-token");
        compare(manager.activeProperties.iconUrl, "https://github.com/favicon.ico");
        verify(manager.activeEntry.iconSource.toString().length > 0);
        verify(manager.activeAuthorTools !== null);
        let api = manager.getProviderApi("github");
        verify(api !== null);
        compare(api, manager.activeApi);
        compare(api.providerId, "github");
        compare(api.buildAccountWebUrl("octocat"), "https://github.com/octocat");
        compare(api.reasonLabel("ci_activity"), "CI Activity");
    }

    function test_managerRejectsAnUnsupportedProvider() {
        compare(Plugin.ProvidersManager.getProviderApi("unsupported"), null);
    }

    name: "ProvidersManager"
}
