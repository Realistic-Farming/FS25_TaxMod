-- Engine-style hook chaining for tests that drive main.lua's real lifecycle hooks
-- (the prelude's Utils.appendedFunction keeps only the new function).
function Utils.appendedFunction(old, new)
    if old == nil then return new end
    return function(...) old(...); return new(...) end
end
function Utils.prependedFunction(old, new)
    if old == nil then return new end
    return function(...) new(...); return old(...) end
end
