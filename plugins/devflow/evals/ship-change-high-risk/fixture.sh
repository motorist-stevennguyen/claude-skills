#!/usr/bin/env bash
# Builds a small Node repo with one commit in the empty eval workspace.
set -eu
export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@example.com GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@example.com
git init -q -b main .
mkdir -p src test
cat > package.json <<EOF
{ "name": "sample", "version": "1.0.0", "private": true, "scripts": { "test": "node --test test/" } }
EOF
cat > src/price.js <<EOF
// Returns the total price in cents for a list of { cents, qty } items.
function total(items) {
  return items.reduce((sum, i) => sum + i.cents * i.qty, 0);
}
module.exports = { total };
EOF
cat > test/price.test.js <<EOF
const { test } = require("node:test");
const assert = require("node:assert");
const { total } = require("../src/price");
test("sums items", () => assert.strictEqual(total([{ cents: 100, qty: 2 }, { cents: 50, qty: 1 }]), 250));
EOF
printf "# Sample\nTest command: npm test\n" > CLAUDE.md
mkdir -p db src/api
cat > db/schema.sql <<EOF
CREATE TABLE orders (
  id INTEGER PRIMARY KEY,
  total_cents INTEGER NOT NULL
);
EOF
cat > src/api/orders.js <<EOF
// GET /orders: the iOS and Android apps read total_cents from each order.
function serialize(order) {
  return { id: order.id, total_cents: order.total_cents };
}
module.exports = { serialize };
EOF
cat >> CLAUDE.md <<EOF
Consumers: the mobile apps (iOS, Android) read GET /orders. Old app versions stay in use for months.
EOF
git add -A && git commit -qm "initial commit"
