// AutoMarkOperator.test.js - verifies the or and and operator values, their validity check and their settings labels.

"use strict";

const assert = require("node:assert/strict");
const { createRegistry, loadModule } = require("../../../../../Helpers/QmlJavaScript");

const operator = loadModule("src/Plugin/JS/Contracts/Automation/AutoMarkOperator.js", createRegistry());

assert.equal(operator.Or, "or");
assert.equal(operator.And, "and");
assert.equal(operator.isValid(operator.Or), true);
assert.equal(operator.isValid(operator.And), true);
assert.equal(operator.isValid("any"), false, "the old any value is no longer an operator");
assert.equal(operator.isValid("all"), false, "the old all value is no longer an operator");
assert.equal(operator.label(operator.Or), "Or");
assert.equal(operator.label(operator.And), "And");
assert.equal(operator.label("unknown"), "");

console.log("AutoMarkOperator tests passed");
