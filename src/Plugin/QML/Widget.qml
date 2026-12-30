// Widget.qml - GitHub Inbox entry point for Dux; composes the bar pill and popup views around one WidgetController.
//
// The controller owns the inbox services, their state and the work that connects them. This file maps the controller's
// data onto the bar pill and popup views, and routes the few host calls (closing the popup, opening settings) that the
// host's PluginComponent owns.
import "."
pragma ComponentBehavior: Bound
import QtQml
import QtQuick
import qs.Common
import qs.Modules.Plugins
import qs.Services

PluginComponent {
    // =========================================================================
    //  BAR PILLS
    // =========================================================================
    // =========================================================================
    //  POPOUT
    // =========================================================================

    id: root

    property alias errorMessage: controller.errorMessage
    property alias inboxMessages: controller.inboxMessages
    property alias messagesForView: controller.messagesForView
    property bool popoutVisible: false
    // Aliases keep the most used inbox state readable from the widget itself.
    readonly property var providerApi: controller.providerApi
    property bool workerScriptsEnabled: true

    layerNamespacePlugin: PluginConstants.pluginNamespaceId
    popoutHeight: controller.popoutHeightPixels
    popoutWidth: Math.round(PluginConstants.popoutBaseWidthPx * PluginConstants.popoutWidthScale)

    // Owns the services and the inbox state; the host's data and worker setting are passed in as inputs.
    WidgetController {
        id: controller

        objectName: "widgetController"
        pluginData: root.pluginData
        pluginService: root.pluginService
        popoutVisible: root.popoutVisible
        workerScriptsEnabled: root.workerScriptsEnabled
    }

    horizontalBarPill: Component {
        InboxBarPill {
            countText: controller.barCountText
            iconSize: root.iconSize
            providerIconFallback: controller.providerIconFallback
            providerIconPrimary: controller.providerIconPrimary
            textSize: root.textSize
            tokenConfigured: controller.token !== ""
            unreadCount: controller.unreadCount
        }

    }

    popoutContent: Component {
        InboxPopoutContent {
            authorRequestCallback: controller.enrichmentService.requestThreadAuthors
            authorsByThread: controller.authorsByThread
            closePopoutCallback: function() {
                root.closePopout();
            }
            details: controller.popoutDetails
            errorMessage: controller.errorMessage
            expandedDateGroupsState: controller.expandedDateGroupsState
            expandedReposState: controller.expandedReposState
            groupItemLimit: controller.groupItemLimit
            groupingMode: controller.groupingMode
            inboxHeight: root.popoutHeight
            isAuthorFetching: controller.authorService.isBusy
            isDownloadingAvatars: controller.cacheService.isDownloadingAvatars
            isLoading: controller.fetchService.isLoading
            isOperating: controller.operationService.isBusy
            lastUpdated: controller.lastUpdated
            messages: controller.messagesForView
            openSettingsCallback: function() {
                root.closePopout();
                PopoutService.openSettingsWithTab(SettingsTabs.pluginPrefix + PluginConstants.pluginNamespaceId);
            }
            operationService: controller.operationService
            participationFilter: controller.participationFilter
            persistExpandedDateGroupsCallback: function(state) {
                controller.persistExpandedDateGroups(state);
            }
            persistExpandedReposCallback: function(state) {
                controller.persistExpandedRepos(state);
            }
            popupOpen: root.popoutVisible
            preferencesService: controller.preferencesService
            readFilter: controller.readFilter
            refreshCallback: function() {
                controller.refreshNow();
            }
            showAuthorInfo: controller.loadAuthorInfo
            titleLines: controller.titleLines
            tokenConfigured: controller.token !== ""
            unreadCount: controller.unreadCount
            visibilityChangedCallback: function(visible) {
                root.popoutVisible = visible;
            }
        }

    }

    verticalBarPill: Component {
        InboxBarPill {
            countText: controller.barCountText
            iconSize: root.iconSize
            providerIconFallback: controller.providerIconFallback
            providerIconPrimary: controller.providerIconPrimary
            textSize: root.textSize
            tokenConfigured: controller.token !== ""
            unreadCount: controller.unreadCount
            vertical: true
        }

    }

}
