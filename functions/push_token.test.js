const assert = require("assert");
const { isLatestTokenOwner } = require("./push_token");
const doc = (id, ms) => ({ id, data: () => ({ lastTokenUpdated: ms === null ? undefined : { toMillis: () => ms } }) });

assert.strictEqual(isLatestTokenOwner("a", [doc("a", 1)]), true);
assert.strictEqual(isLatestTokenOwner("old", [doc("old", 1), doc("new", 2)]), false);
assert.strictEqual(isLatestTokenOwner("new", [doc("old", 1), doc("new", 2)]), true);
assert.strictEqual(isLatestTokenOwner("old", [doc("old", null), doc("new", 2)]), false);
assert.strictEqual(isLatestTokenOwner("x", []), true);
console.log("push_token ok");
