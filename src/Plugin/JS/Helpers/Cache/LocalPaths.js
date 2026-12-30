// LocalPaths.js - converts between file URLs from Qt and the local paths that process arguments and folder links need.

.pragma library

.import "../PluginJsConstants.js" as PluginJsConstants

// Turn a file URL such as file:///home/a%20b/script.sh into /home/a b/script.sh.
function fromUrl(urlText) {
    return decodeURIComponent(String(urlText).replace(PluginJsConstants.localFileUrlPrefix, ""));
}

// Turn a local path such as /home/a b/cache#1 into file:///home/a%20b/cache%231, encoding each segment so no character ends the path early.
function toUrl(localPath) {
    return (
        PluginJsConstants.localFileUrlPrefix +
        String(localPath)
            .split("/")
            .map((segment) => encodeURIComponent(segment))
            .join("/")
    );
}
