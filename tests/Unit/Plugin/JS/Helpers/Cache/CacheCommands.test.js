// CacheCommands.test.js - runs the cache scripts with unsafe-looking arguments and checks their real effects.

"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");

const scriptsDirectory = path.resolve(__dirname, "../../../../../../src/Plugin/QML/Services/Scripts");
const cacheCommands = loadModule("src/Plugin/JS/Helpers/Cache/CacheCommands.js", createRegistry());

// Run a command built by CacheCommands exactly as a process would, with its own cache root.
function runCommand(command, environment) {
    return spawnSync(command[0], command.slice(1), { encoding: "utf8", env: { ...process.env, ...environment } });
}

const workspace = fs.mkdtempSync(path.join(os.tmpdir(), "cache-scripts-"));
try {
    // The cache root name is one argument: shell characters in it must never run.
    const resolveCommand = cacheCommands.buildCacheRootResolveCommand(
        path.join(scriptsDirectory, "ResolveCacheRoot.sh"),
        "plugin; touch " + path.join(workspace, "unexpected")
    );
    const resolved = runCommand(resolveCommand, { XDG_CACHE_HOME: workspace });
    assert.equal(resolved.status, 0, resolved.stderr);
    assert.equal(resolved.stdout.trim(), workspace + "/plugin; touch " + path.join(workspace, "unexpected"));
    assert.equal(fs.existsSync(path.join(workspace, "unexpected")), false);

    // Reset empties the root and recreates the objects and avatars directories.
    const cacheRoot = path.join(workspace, "cache");
    fs.mkdirSync(path.join(cacheRoot, "old"), { recursive: true });
    fs.writeFileSync(path.join(cacheRoot, "cache.json"), "{}");
    const resetCommand = cacheCommands.buildCacheResetCommand(
        path.join(scriptsDirectory, "ResetCache.sh"),
        cacheRoot,
        path.join(cacheRoot, "objects"),
        path.join(cacheRoot, "avatars")
    );
    const reset = runCommand(resetCommand, {});
    assert.equal(reset.status, 0, reset.stderr);
    assert.deepEqual(fs.readdirSync(cacheRoot).sort(), ["avatars", "objects"]);
    assert.equal(fs.existsSync(path.join(cacheRoot, "cache.json")), false);

    // Validation reports missing avatars and removes non-image files; real images are kept.
    const avatarDirectory = path.join(workspace, "avatars");
    fs.mkdirSync(avatarDirectory);
    const textAvatar = path.join(avatarDirectory, "text.png");
    const imageAvatar = path.join(avatarDirectory, "image.png");
    const missingAvatar = path.join(avatarDirectory, "missing.png");
    fs.writeFileSync(textAvatar, "this is not an image");
    fs.writeFileSync(imageAvatar, Buffer.from("89504e470d0a1a0a0000000d49484452", "hex"));
    const validationCommand = cacheCommands.buildAvatarValidationCommand(
        path.join(scriptsDirectory, "ValidateAvatars.sh"),
        [missingAvatar, textAvatar, imageAvatar]
    );
    const validation = runCommand(validationCommand, {});
    assert.equal(validation.status, 0, validation.stderr);
    assert.deepEqual(validation.stdout.trim().split("\n"), ["missing", "text"]);
    assert.equal(fs.existsSync(textAvatar), false);
    assert.equal(fs.existsSync(imageAvatar), true);
} finally {
    fs.rmSync(workspace, { recursive: true, force: true });
}

console.log("Cache command tests passed");
