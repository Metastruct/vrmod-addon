-- GMod Lua -> LuaJIT source translator.
-- Handles != ! && || // /* */ and `continue`; strings, long strings and
-- comments are never altered. Newlines are preserved, so line numbers match.
local M = {}

local function longBracket(src, i)
	local eq = src:match("^%[(=*)%[", i)
	if not eq then return end
	local _, e = src:find("]" .. eq .. "]", i + #eq + 2, true)
	if not e then error("unfinished long bracket") end
	return e
end

local function onlyNewlines(s) return " " .. s:gsub("[^\n]", "") end

-- returns a list of { kind, text } with kind = space|comment|string|name|number|op
local function tokenize(src)
	local toks, i, n = {}, 1, #src
	local function add(kind, text) toks[#toks + 1] = { kind, text } end
	if src:sub(1, 1) == "#" then
		local e = (src:find("\n", 1, true) or n + 1) - 1
		add("space", "") i = e + 1
	end
	while i <= n do
		local c, c2 = src:sub(i, i), src:sub(i, i + 1)
		local e
		if c:find("%s") then
			_, e = src:find("^%s+", i)
			add("space", src:sub(i, e))
		elseif c2 == "--" then
			e = src:sub(i + 2, i + 2) == "[" and longBracket(src, i + 2)
			if not e then e = (src:find("\n", i, true) or n + 1) - 1 end
			add("comment", src:sub(i, e))
		elseif c2 == "//" then
			e = (src:find("\n", i, true) or n + 1) - 1
			add("comment", "")
		elseif c2 == "/*" then
			_, e = src:find("*/", i + 2, true)
			if not e then error("unfinished /* comment") end
			add("comment", onlyNewlines(src:sub(i, e)))
		elseif c == '"' or c == "'" then
			e = i + 1
			while true do
				local ch = src:sub(e, e)
				if ch == "" then error("unfinished string") end
				if ch == "\\" then e = e + 2
				elseif ch == c then break
				else e = e + 1 end
			end
			add("string", src:sub(i, e))
		elseif c == "[" and longBracket(src, i) then
			e = longBracket(src, i)
			add("string", src:sub(i, e))
		elseif c:find("[%a_]") then
			_, e = src:find("^[%w_]+", i)
			add("name", src:sub(i, e))
		elseif c:find("%d") or (c == "." and src:find("^%.%d", i)) then
			_, e = src:find("^0[xX][%x%.]+[uUlLiI]*", i)
			if not e then
				_, e = src:find("^[%d%.]+", i)
				local _, e2 = src:find("^[eE][%+%-]?%d+", e + 1)
				e = e2 or e
				_, e2 = src:find("^[uUlLiI]+", e + 1)
				e = e2 or e
			end
			-- "1..x" is a concat, not part of the number
			local dd = src:sub(i, e):find("..", 1, true)
			if dd then e = i + dd - 2 end
			add("number", src:sub(i, e))
		else
			e = i
			for _, op in ipairs { "...", "..", "!=", "~=", "==", "<=", ">=", "&&", "||", "::" } do
				if src:sub(i, i + #op - 1) == op then e = i + #op - 1 break end
			end
			add("op", src:sub(i, e))
		end
		i = e + 1
	end
	return toks
end

local ops = { ["!="] = "~=", ["!"] = " not ", ["&&"] = " and ", ["||"] = " or " }

function M.translate(src)
	src = src:gsub("^\239\187\191", ""):gsub("\r\n", "\n")
	local toks = tokenize(src)
	local stack, prev, uid = {}, nil, 0
	for _, t in ipairs(toks) do
		local kind, text = t[1], t[2]
		if kind == "op" then t[2] = ops[text] or text end
		if kind == "name" and prev ~= "." and prev ~= ":" then
			local top = stack[#stack]
			if text == "for" or text == "while" then
				stack[#stack + 1] = { loop = true }
			elseif text == "do" then
				if top and top.loop and not top.open then top.open = t
				else stack[#stack + 1] = {} end
			elseif text == "repeat" then
				stack[#stack + 1] = { loop = true, open = t }
			elseif text == "if" or text == "function" then
				stack[#stack + 1] = { func = text == "function" }
			elseif text == "end" or text == "until" then
				local b = table.remove(stack)
				if not b then error("unbalanced '" .. text .. "'") end
				if b.label then
					-- the inner do/end keeps `return`/`break` last in its block and
					-- keeps goto from jumping into the scope of a local
					b.open[2] = b.open[2] .. " do"
					t[2] = "end ::" .. b.label .. ":: " .. text
				end
			elseif text == "continue" then
				local loop
				for i = #stack, 1, -1 do
					if stack[i].func then break end
					if stack[i].loop and stack[i].open then loop = stack[i] break end
				end
				if not loop then error("continue outside a loop") end
				if not loop.label then uid = uid + 1 loop.label = "__continue_" .. uid end
				t[2] = "goto " .. loop.label
			end
		end
		if kind ~= "space" and kind ~= "comment" then prev = text end
	end
	local out = {}
	for i, t in ipairs(toks) do out[i] = t[2] end
	return table.concat(out)
end

return M
