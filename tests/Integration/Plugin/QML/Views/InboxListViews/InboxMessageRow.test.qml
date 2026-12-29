// InboxMessageRow.test.qml - tests the real message row's rendered state.
import "../../../../../../src/Plugin/JS/Helpers/Display/MessageRowRules.js" as MessageRowRules
import "../../../../../../src/Plugin/QML" as Plugin
import QtQuick
import QtTest
import qs.Common

TestCase {
    id: testCase

    // The author cap of the active provider; a full author list is this long and the row never shows more.
    readonly property int displayedAuthorCap: Plugin.ProvidersManager.activeProperties.maximumDisplayedAuthors
    // An author count above the cap, so the row has to trim its list.
    readonly property int surplusAuthorCount: 5
    // Card widths: the standard card, the narrow and wide cards of the width sweeps, and two single-line tooltip widths.
    readonly property int cardWidthPx: 420
    readonly property int narrowCardWidthPx: 320
    readonly property int wideCardWidthPx: 520
    readonly property int tooltipNarrowWidthPx: 300
    readonly property int tooltipWideWidthPx: 900
    // Time for a row to finish its layout pass before its geometry is read.
    readonly property int layoutSettleMs: 30
    // The most title lines a card is given; the line sweeps run from one line up to this count.
    readonly property int widestTitleLines: 4
    // The minimum row height is this many medium font lines plus messageRowMinHeightDelta.
    readonly property int minimumRowFontLines: 3
    // Avatar size that a two-line card must exceed, because the fitted avatar grows with the card.
    readonly property int twoLineAvatarMinimumPx: 24
    // Repeat counts that build titles which truncate, wrap or fill the configured line budget.
    readonly property int longTitleRepeats: 3
    readonly property int wrappedTitleRepeats: 40
    readonly property int lineBudgetTitleRepeats: 20
    readonly property int titleWordRepeats: 10
    property var activeRow: null
    property var openedUrls: []

    function createRow(authorCount) {
        let authors = [];
        for (let index = 0; index < authorCount; index++) authors.push({
            "login": "author-" + index,
            "avatarUrl": "",
            "htmlUrl": ""
        })
        let component = Qt.createComponent("../../../../../../src/Plugin/QML/Views/InboxListViews/InboxMessageRow.qml");
        compare(component.status, Component.Ready, component.errorString());
        return component.createObject(this, {
            "width": cardWidthPx,
            "messageData": {
                "threadId": "thread-42",
                "title": "A representative pull request title",
                "subjectType": "PullRequest",
                "repository": "owner/repository",
                "updatedAt": "2026-04-03T12:00:00Z",
                "unread": true,
                "webUrl": "https://github.com/owner/repository/pull/42",
                "repositoryUrl": "https://github.com/owner/repository"
            },
            "authors": authors,
            "showAuthors": true,
            "titleLines": 2,
            "openExternalUrlHandler": function(url) {
                testCase.openedUrls.push(url);
            }
        });
    }

    // The address each link opens, taken from the row the same way a click does.
    function linkUrl(row, linkName) {
        if (linkName === "messageTitleLink")
            return row.webUrl;

        if (linkName === "repositoryLink")
            return row.repositoryWebUrl;

        return MessageRowRules.authorProfileUrl(row.resolvedAuthors[0], row.providerApi);
    }

    // Collect repeated avatar instances so all three edges can be checked, not just the first.
    function namedItems(item, name) {
        let matches = item.objectName === name ? [item] : [];
        for (let child of item.children || []) matches = matches.concat(namedItems(child, name))
        return matches;
    }

    function test_authorCountDoesNotResizeMessageCard() {
        let oneAuthorRow = createRow(1);
        let fullAuthorRow = createRow(displayedAuthorCap);
        compare(fullAuthorRow.height, oneAuthorRow.height);
        oneAuthorRow.destroy();
        fullAuthorRow.destroy();
    }

    // Configured title lines control the gaps, while actual author count leaves the slots stable.
    function test_authorSpacingTracksConfiguredTitleLines() {
        for (let showRepository of [false, true]) {
            let row = createRow(displayedAuthorCap);
            row.showRepositoryInfo = showRepository;
            row.extraHeight = showRepository ? 0 : Plugin.PluginConstants.repositoryGroupMessageExtraHeightPx;
            row.titleLines = 1;
            wait(layoutSettleMs);
            let compactSpacing = row.authorRowSpacing;
            let compactHeight = row.height;
            row.titleLines = widestTitleLines;
            wait(layoutSettleMs);
            verify(row.height > compactHeight);
            verify(row.authorRowSpacing > compactSpacing);
            let expandedSpacing = row.authorRowSpacing;
            let expandedHeight = row.height;
            row.authors = row.authors.slice(0, 2);
            wait(layoutSettleMs);
            compare(row.authorRowSpacing, expandedSpacing);
            compare(row.height, expandedHeight);
            row.destroy();
        }
    }

    function test_authorsAreCappedAtThree() {
        let row = createRow(surplusAuthorCount);
        compare(row.limitedAuthors.length, displayedAuthorCap);
        row.destroy();
    }

    // Fit avatars inside unchanged cards for both grouping styles, widths and title-line settings.
    function test_avatarSizesAndSpacingFitCards() {
        for (let width of [narrowCardWidthPx, wideCardWidthPx]) {
            for (let showRepository of [false, true]) {
                for (let lines = 1; lines <= widestTitleLines; lines++) {
                    let row = createRow(displayedAuthorCap);
                    row.width = width;
                    row.showRepositoryInfo = showRepository;
                    row.extraHeight = showRepository ? 0 : Plugin.PluginConstants.repositoryGroupMessageExtraHeightPx;
                    row.titleLines = lines;
                    wait(layoutSettleMs);
                    let avatars = namedItems(row, "authorAvatar");
                    compare(avatars.length, displayedAuthorCap);
                    avatars.sort((left, right) => {
                        return left.mapToItem(row, 0, 0).y - right.mapToItem(row, 0, 0).y;
                    });
                    let previousBottom = 0;
                    for (let avatar of avatars) {
                        let point = avatar.mapToItem(row, 0, 0);
                        compare(avatar.width, row.avatarSize);
                        compare(avatar.height, row.avatarSize);
                        verify(point.y >= Theme.spacingS, "Top inset: " + point.y + ", width=" + width + ", lines=" + lines + ", repository=" + showRepository);
                        verify(point.y + avatar.height <= row.height - Theme.spacingS);
                        verify(point.x >= Theme.spacingS);
                        verify(point.x + avatar.width <= row.width - Theme.spacingS);
                        if (previousBottom > 0)
                            verify(point.y - previousBottom >= row.authorRowSpacing, "Avatar gap: " + (point.y - previousBottom) + ", expected=" + row.authorRowSpacing + ", width=" + width + ", lines=" + lines + ", repository=" + showRepository);

                        previousBottom = point.y + avatar.height;
                    }
                    let repository = findChild(row, "repositoryAvatar");
                    compare(repository.width, row.avatarSize);
                    compare(repository.height, row.avatarSize);
                    let authorPadding = showRepository ? 2 * Theme.spacingS + 2 * row.minimumAuthorRowSpacing : Theme.spacingM + Plugin.PluginConstants.messageRowAuthorColumnPaddingDelta;
                    let expectedHeight = Math.max(Theme.fontSizeMedium * minimumRowFontLines + Plugin.PluginConstants.messageRowMinHeightDelta, row.contentMinHeight, displayedAuthorCap * (Theme.fontSizeMedium + Plugin.PluginConstants.messageAuthorRowHeightDelta) + authorPadding) + row.extraHeight;
                    compare(row.height, expectedHeight);
                    if (lines === 2)
                        verify(row.avatarSize > twoLineAvatarMinimumPx);

                    row.destroy();
                }
            }
        }
    }

    // Full link text is included only when Qt actually elides it, not based on character counts.
    function test_browserTooltipsFollowElision() {
        let row = createRow(1);
        row.width = tooltipNarrowWidthPx;
        row.showRepositoryInfo = true;
        row.titleLines = 1;
        row.messageData = Object.assign({
        }, row.messageData, {
            "title": "A long title that cannot fit within the configured single visible line".repeat(longTitleRepeats),
            "repository": "long-organization-name/long-repository-name"
        });
        row.authors = [{
            "login": "a-very-long-author-name-that-will-be-truncated"
        }];
        wait(layoutSettleMs);
        for (let pair of [["messageTitleText", "messageTitleTooltip", "messageTitleLink", "Open web page"], ["repositoryNameText", "repositoryTooltip", "repositoryLink", "Open repo web page"], ["authorNameText", "authorTooltip", "authorProfileLink", "Open author's web page"]]) {
            let label = findChild(row, pair[0]);
            let tooltip = findChild(row, pair[1]);
            verify(label.truncated);
            compare(tooltip.text, label.text + "\n" + pair[pair.length - 1] + "\n" + linkUrl(row, pair[2]));
            compare(tooltip.multiline, true);
            compare(tooltip.target, label);
            compare(tooltip.hoverArea.objectName, pair[2]);
        }
        row.width = tooltipWideWidthPx;
        row.messageData = Object.assign({
        }, row.messageData, {
            "title": "PR",
            "repository": "o/r"
        });
        row.authors = [{
            "login": "a"
        }];
        wait(layoutSettleMs);
        for (let pair of [["messageTitleText", "messageTitleTooltip", "messageTitleLink", "Open web page"], ["repositoryNameText", "repositoryTooltip", "repositoryLink", "Open repo web page"], ["authorNameText", "authorTooltip", "authorProfileLink", "Open author's web page"]]) {
            compare(findChild(row, pair[0]).truncated, false);
            compare(findChild(row, pair[1]).text, pair[pair.length - 1] + "\n" + linkUrl(row, pair[2]));
        }
        row.destroy();
    }

    // Verify the cache-to-row-to-image path, rather than only checking author metadata.
    function test_cachedAuthorAvatarLoadsFromDisk() {
        let row = createRow(0);
        let localUrl = String(Qt.resolvedUrl("../../../../../../images/github-mark.svg"));
        row.authors = [{
            "login": "octocat",
            "avatarUrl": localUrl,
            "htmlUrl": "https://github.com/octocat"
        }];
        compare(MessageRowRules.authorAvatarUrl(row.authors[0], row.providerApi), localUrl);
        let avatar = findChild(row, "authorAvatar");
        verify(avatar);
        compare(avatar.source, localUrl);
        compare(avatar.loadableSource, localUrl);
        tryCompare(avatar, "imageReady", true);
        row.destroy();
    }

    // Date cards use a tighter font budget without changing the repository-group sizing formula.
    function test_dateHeightIsTighterAndIndependentOfActualTitle() {
        let row = createRow(displayedAuthorCap);
        row.showRepositoryInfo = true;
        row.titleLines = 2;
        let previousDateHeight = Theme.fontSizeMedium * 2 + Plugin.PluginConstants.messageRowContentMinHeightDelta + 2 * (Theme.fontSizeMedium + Plugin.PluginConstants.messageRowTitleLineHeightDelta) + 2 * row.mainInfoSpacing + row.repositoryRowHeight;
        verify(row.height < previousDateHeight);
        let height = row.height;
        row.messageData = Object.assign({
        }, row.messageData, {
            "title": "A short title"
        });
        compare(row.height, height);
        row.messageData = Object.assign({
        }, row.messageData, {
            "title": "A very long wrapped title ".repeat(wrappedTitleRepeats)
        });
        compare(row.height, height);
        row.authors = row.authors.slice(0, 1);
        compare(row.height, height);
        row.showRepositoryInfo = false;
        row.extraHeight = Plugin.PluginConstants.repositoryGroupMessageExtraHeightPx;
        for (let lines = 1; lines <= widestTitleLines; lines++) {
            row.titleLines = lines;
            let contentBudget = Theme.fontSizeMedium * 2 + Plugin.PluginConstants.messageRowContentMinHeightDelta + lines * (Theme.fontSizeMedium + Plugin.PluginConstants.messageRowTitleLineHeightDelta) + row.mainInfoSpacing;
            let authorBudget = displayedAuthorCap * (Theme.fontSizeMedium + Plugin.PluginConstants.messageAuthorRowHeightDelta) + Theme.spacingM + Plugin.PluginConstants.messageRowAuthorColumnPaddingDelta;
            compare(row.height, Math.max(Theme.fontSizeMedium * minimumRowFontLines + Plugin.PluginConstants.messageRowMinHeightDelta, contentBudget, authorBudget) + Plugin.PluginConstants.repositoryGroupMessageExtraHeightPx);
        }
        row.destroy();
    }

    function test_invalidUrlDoesNotOpenOrClosePopout() {
        openedUrls = [];
        activeRow = createRow(0);
        activeRow.messageData = Object.assign({
        }, activeRow.messageData, {
            "webUrl": "file:///etc/passwd",
            "repositoryUrl": "file:///etc/passwd",
            "repository": ""
        });
        closeSpy.clear();
        activeRow.openMessageUrl();
        compare(openedUrls.length, 0);
        compare(closeSpy.count, 0);
        activeRow.destroy();
        activeRow = null;
    }

    // A tooltip never shows an address that a click would refuse to open.
    function test_linkTooltipOmitsBlockedAddress() {
        let row = createRow(0);
        compare(MessageRowRules.linkTooltipText("", "Open web page", "https://example.com/elsewhere", row.providerApi), "Open web page");
        compare(MessageRowRules.linkTooltipText("Label", "Open web page", "", row.providerApi), "Label\nOpen web page");
        row.destroy();
    }

    // The row reports that it needs authors once for each thread, and only when it may ask and has none.
    function test_rowReportsMissingAuthorsOncePerThread() {
        let row = createRow(0);
        let requestedThreads = [];
        row.requestAuthors.connect(function(threadId) {
            requestedThreads.push(threadId);
        });
        row.messageData = Object.assign({
        }, row.messageData, {
            "threadId": "thread-43"
        });
        compare(requestedThreads.length, 1);
        compare(requestedThreads[0], "thread-43");
        row.messageData = Object.assign({
        }, row.messageData, {
            "threadId": "thread-44"
        });
        compare(requestedThreads.length, 2);
        compare(requestedThreads[1], "thread-44");
        row.allowAuthorRequests = false;
        row.messageData = Object.assign({
        }, row.messageData, {
            "threadId": "thread-45"
        });
        compare(requestedThreads.length, 2);
        row.destroy();
    }

    // A row whose authors are already known does not report a need for them.
    function test_rowWithAuthorsDoesNotReportAuthorNeed() {
        let row = createRow(1);
        let requestedThreads = [];
        row.requestAuthors.connect(function(threadId) {
            requestedThreads.push(threadId);
        });
        row.messageData = Object.assign({
        }, row.messageData, {
            "threadId": "thread-46"
        });
        compare(requestedThreads.length, 0);
        row.destroy();
    }

    // The repository row and metadata keep the new theme-relative gap without overflowing cards.
    function test_messageContentGapsFitCard() {
        for (let width of [narrowCardWidthPx, wideCardWidthPx]) {
            let row = createRow(displayedAuthorCap);
            row.width = width;
            row.showRepositoryInfo = true;
            for (let lines = 1; lines <= widestTitleLines; lines++) {
                row.titleLines = lines;
                row.messageData = Object.assign({
                }, row.messageData, {
                    "title": "A wrapped title using the configured line budget ".repeat(lineBudgetTitleRepeats)
                });
                wait(layoutSettleMs);
                let title = findChild(row, "messageTitleLink");
                let repository = findChild(row, "repositoryLink");
                let metadata = findChild(row, "messageMetadataRow");
                let gap = Theme.spacingXS + Plugin.PluginConstants.messageMainInfoColumnSpacingDelta;
                let titleGap = repository.mapToItem(row, 0, 0).y - title.mapToItem(row, 0, 0).y - title.height;
                let metadataGap = metadata.mapToItem(row, 0, 0).y - repository.mapToItem(row, 0, 0).y - repository.height;
                verify(titleGap >= gap, "Title gap=" + titleGap + ", expected=" + gap);
                verify(metadataGap >= gap, "Metadata gap=" + metadataGap + ", expected=" + gap);
                verify(metadata.mapToItem(row, 0, 0).y + metadata.height <= row.height - Theme.spacingS, "Metadata bottom=" + (metadata.mapToItem(row, 0, 0).y + metadata.height) + ", card=" + row.height);
            }
            row.destroy();
        }
    }

    function test_messageTitleAndMetadataRender() {
        let row = createRow(1);
        compare(row.title, "A representative pull request title");
        compare(row.subjectDisplay, "PR #42");
        verify(row.height > 0);
        row.destroy();
    }

    function test_openReadMessageDoesNotRequestReadMutation() {
        openedUrls = [];
        activeRow = createRow(1);
        activeRow.messageData = Object.assign({
        }, activeRow.messageData, {
            "unread": false
        });
        closeSpy.clear();
        readAfterOpenSpy.clear();
        activeRow.openMessageUrl();
        compare(openedUrls.length, 1);
        compare(closeSpy.count, 1);
        compare(readAfterOpenSpy.count, 0);
        activeRow.destroy();
        activeRow = null;
    }

    function test_openUnreadMessageClosesOpensAndRequestsRead() {
        openedUrls = [];
        activeRow = createRow(1);
        closeSpy.clear();
        readAfterOpenSpy.clear();
        let titleLink = findChild(activeRow, "messageTitleLink");
        verify(titleLink);
        verify(titleLink.width > 0);
        verify(titleLink.height > 0);
        activeRow.openMessageUrl();
        compare(openedUrls, ["https://github.com/owner/repository/pull/42"]);
        compare(closeSpy.count, 1);
        compare(readAfterOpenSpy.count, 1);
        compare(readAfterOpenSpy.signalArguments[0][0], "thread-42");
        activeRow.destroy();
        activeRow = null;
    }

    function test_repositoryAndAuthorLinksCloseAndOpenTheirValidatedUrls() {
        openedUrls = [];
        activeRow = createRow(1);
        closeSpy.clear();
        activeRow.openRepository();
        activeRow.openAuthorProfile("https://github.com/author-0");
        compare(openedUrls, ["https://github.com/owner/repository", "https://github.com/author-0"]);
        compare(closeSpy.count, 2);
        activeRow.destroy();
        activeRow = null;
    }

    // Keep all colors theme-derived while names are subdued less than the metadata.
    function test_secondaryTextContrast() {
        let row = createRow(1);
        row.showRepositoryInfo = true;
        let secondary = Theme.withAlpha(Theme.surfaceVariantText, Plugin.PluginConstants.messageSecondaryTextOpacity);
        let metadata = Theme.withAlpha(Theme.surfaceVariantText, Plugin.PluginConstants.messageMetadataTextOpacity);
        compare(String(findChild(row, "repositoryNameText").color), String(secondary));
        compare(String(findChild(row, "authorNameText").color), String(secondary));
        compare(findChild(row, "repositoryNameText").font.pixelSize, Theme.fontSizeSmall);
        compare(findChild(row, "authorNameText").font.pixelSize, Theme.fontSizeSmall + Plugin.PluginConstants.authorNameFontSizeDelta);
        for (let label of findChild(row, "messageMetadataRow").children) compare(String(label.color), String(metadata))
        for (let label of findChild(row, "messageMetadataRow").children) compare(label.font.pixelSize, Theme.fontSizeSmall + Plugin.PluginConstants.messageMetadataFontSizeDelta)
        verify(metadata.a < secondary.a);
        compare(findChild(row, "messageTitleText").color, Theme.surfaceText);
        row.destroy();
    }

    // Increasing the configured title lines must remove redundant full-title tooltip text.
    function test_titleTooltipRespectsConfiguredLineLimit() {
        let row = createRow(0);
        row.width = narrowCardWidthPx;
        row.titleLines = 1;
        row.messageData = Object.assign({
        }, row.messageData, {
            "title": "A title word ".repeat(titleWordRepeats)
        });
        let title = findChild(row, "messageTitleText");
        let tooltip = findChild(row, "messageTitleTooltip");
        tryCompare(title, "truncated", true);
        row.titleLines = widestTitleLines;
        tryCompare(title, "truncated", false);
        compare(tooltip.text, Plugin.PluginConstants.openWebPageTooltipText + "\n" + row.webUrl);
        row.destroy();
    }

    name: "InboxMessageRow"
    visible: true

    SignalSpy {
        id: closeSpy

        signalName: "closePopout"
        target: testCase.activeRow
    }

    SignalSpy {
        id: readAfterOpenSpy

        signalName: "markReadAfterOpen"
        target: testCase.activeRow
    }

}
