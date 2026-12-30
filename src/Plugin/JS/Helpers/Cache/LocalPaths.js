// LocalPaths.js - converts a file URL from Qt into the local path that a process argument needs.

.pragma library

.import "../PluginJsConstants.js" as PluginJsConstants

// Turn a file URL such as file:///home/a%20b/script.sh into /home/a b/script.sh.
function fromUrl(urlText) {
    return decodeURIComponent(String(urlText).replace(PluginJsConstants.localFileUrlPrefix, ""));
}
