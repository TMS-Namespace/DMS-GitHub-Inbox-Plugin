// FindDmsSource.js - locates the installed Dux shell sources used by host audits and native control checks.

"use strict";

const fs = require("node:fs");
const path = require("node:path");

// Prefer an explicit root, then the packaged folder, then the newest copy a running Dux shell has unpacked.
function findDmsSource(
    environment = process.env,
    packagedRoot = "/usr/share/quickshell/dms",
    runtimeDirectory = environment.XDG_RUNTIME_DIR || ""
) {
    if (environment.DMS_SOURCE_ROOT) return environment.DMS_SOURCE_ROOT;
    // Dux 2.2 and newer ship the sources inside its program and unpack them into the runtime directory.
    const unpackedRoot = runtimeDirectory ? path.join(runtimeDirectory, "dms-shell") : "";
    const unpacked =
        unpackedRoot && fs.existsSync(unpackedRoot)
            ? fs
                  .readdirSync(unpackedRoot)
                  .map((name) => path.join(unpackedRoot, name))
                  .sort((left, right) => fs.statSync(right).mtimeMs - fs.statSync(left).mtimeMs)
            : [];
    return (
        [packagedRoot, ...unpacked].find((root) => fs.existsSync(path.join(root, "DCommon", "Widgets"))) || packagedRoot
    );
}

module.exports = { findDmsSource };
