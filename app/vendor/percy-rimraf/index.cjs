const { rm } = require("node:fs")

// The version matches Percy's rimraf dependency so npm uses this local package.
// Remove it when the fix in percy/cli#2500 is released.
module.exports = function rimraf(path, callback) {
  rm(path, { recursive: true, force: true, maxRetries: 3 }, callback)
}
