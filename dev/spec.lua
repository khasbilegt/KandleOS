-- Minimal spec runner for the bundled luajit. Usage: luajit spec.lua file_spec.lua ...
local repo = arg[0]:match("^(.*)/dev/[^/]*$")
package.path = repo .. "/kandleos.koplugin/?.lua;" .. package.path

local failed, passed, prefix = 0, 0, ""
function describe(name, fn)
    local before = prefix
    prefix = prefix .. name .. " "
    fn()
    prefix = before
end
function it(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL " .. prefix .. name .. "\n" .. err)
    end
end
local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
function eq(expected, actual)
    if not same(expected, actual) then
        error(("expected %s, got %s"):format(tostring(expected), tostring(actual)), 2)
    end
end

for _, file in ipairs(arg) do dofile(file) end
print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
