// ThreadActionVerb.js - the thread actions that the provider API builds requests for, shared by the host and providers.
// The host passes one of these verbs to the provider; a provider returns no request for any other verb.

.pragma library

// Mark one thread as read.
var Read = "read";
// Mark one thread as unread again.
var Unread = "unread";
// Mark one thread as done, which removes it from the inbox.
var Done = "done";
