// AutoMarkAction.test.js - verifies the auto-mark action values, their validity check and their settings labels.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");

const action = loadModule("src/Plugin/JS/Contracts/Automation/AutoMarkAction.js", createRegistry());

assert.equal(action.Read, "read");
assert.equal(action.Done, "done");
assert.equal(action.isValid(action.Read), true);
assert.equal(action.isValid(action.Done), true);
assert.equal(action.isValid("unread"), false);
assert.equal(action.isValid(""), false);
assert.equal(action.isValid(undefined), false);
assert.equal(action.label(action.Read), "Mark as read");
assert.equal(action.label(action.Done), "Mark as done");
assert.equal(action.label("unknown"), "");

assert.equal(action.name(action.Read), "Read");
assert.equal(action.name(action.Done), "Done");
assert.equal(action.name("unknown"), "");

console.log("AutoMarkAction tests passed");
