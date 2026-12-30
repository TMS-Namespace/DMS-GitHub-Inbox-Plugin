// AutoMarkProblem.test.js - verifies that each auto-mark problem has a stable value, a validity check and a settings sentence.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");

const problem = loadModule("src/Plugin/JS/Contracts/Automation/AutoMarkProblem.js", createRegistry());
const allProblems = [problem.NoTrigger, problem.NoScope];

assert.equal(new Set(allProblems).size, allProblems.length, "every problem needs its own value");
for (const value of allProblems) {
    assert.equal(problem.isValid(value), true, value + " must be valid");
    assert.notEqual(problem.label(value), "", value + " must have a sentence for the settings page");
    assert.equal(problem.label(value).includes("\u2014"), false, value + " sentence must not use a dash");
}
assert.equal(problem.isValid("unknown"), false);
assert.equal(problem.label("unknown"), "");

console.log("AutoMarkProblem tests passed");
