// InboxOperationKind.js - the inbox actions that change read or done state, as used in operation requests and updates.
// The values are the stored action names; the thread and repository actions are applied by InboxOperationRules.js.

.pragma library

// Mark every message of one repository as done, or every message of the selected threads.
var RepoDone = "repo_done";
var ThreadsDone = "threads_done";
// Mark one thread as done, and the provider-side sync and revert steps that follow it.
var ThreadDone = "thread_done";
var ThreadDoneSync = "thread_done_sync";
var ThreadDoneRevert = "thread_done_revert";
// Mark every message, one repository's messages, or the selected threads as read.
var AllRead = "all_read";
var RepoRead = "repo_read";
var ThreadsRead = "threads_read";
// Mark one thread as unread again.
var ThreadUnread = "thread_unread";
// Mark one thread as read, and the provider-side sync step that follows a local read.
var ThreadRead = "thread_read";
var ThreadReadSync = "thread_read_sync";
var ThreadReadRevert = "thread_read_revert";
// Mark one thread as read, and the pending state kept until the provider confirms it.
var ThreadReadPending = "thread_read_pending";
