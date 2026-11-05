local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local src = fs.readFile(process.args[1])
local natif = process.args[2] == "natif"
print("codegenEnabled", natif)
local f = luau.load(src, { debugName = "bundle", codegenEnabled = natif, injectGlobals = true })
f()
