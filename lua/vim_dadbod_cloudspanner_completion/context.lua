-- Heuristic SQL context parser.
--
-- Given the buffer + the text before the cursor, determine:
--   - position: "table" | "column" | "any" (what kind of identifier fits here)
--   - from_tables: real table names referenced in FROM/JOIN of the current statement
--   - alias_map: alias -> table name
--   - qualifier: if cursor follows "alias." or "table.", the bare identifier
--
-- This is intentionally simple — single regex-style tokenization, no real
-- SQL grammar. Edge cases (subqueries, CTEs, nested parens) will be
-- approximate. Good enough for the common interactive case.

local M = {}

local KW_TABLE = {
	from = true, join = true, update = true, into = true, table = true,
}
local KW_COLUMN = {
	select = true, where = true, set = true, by = true, having = true,
	["and"] = true, ["or"] = true, ["on"] = true, distinct = true, values = true,
	-- ORDER BY / GROUP BY: 'order' and 'group' alone don't gate; 'by' does
}
local KW_STOP = {
	-- Tokens that end a FROM/JOIN clause's table list
	where = true, group = true, order = true, having = true, limit = true,
	union = true, ["on"] = true, ["join"] = true, ["where"] = true,
	["where"] = true, ["set"] = true, ["values"] = true,
	["left"] = true, ["right"] = true, ["inner"] = true, ["outer"] = true,
	["full"] = true, ["cross"] = true,
	[";"] = true, [")"] = true,
}

local function tokenize(text)
	local tokens, pos = {}, 1
	while pos <= #text do
		local c = text:sub(pos, pos)
		if c:match("%s") then
			pos = pos + 1
		elseif c == "`" then
			local close = text:find("`", pos + 1, true)
			if close then
				table.insert(tokens, text:sub(pos, close))
				pos = close + 1
			else
				pos = pos + 1
			end
		elseif c:match("[%w_]") then
			local _, e = text:find("[%w_]+", pos)
			table.insert(tokens, text:sub(pos, e))
			pos = e + 1
		elseif c == "," or c == ";" or c == "(" or c == ")" or c == "." or c == "=" then
			table.insert(tokens, c)
			pos = pos + 1
		elseif c == "-" and text:sub(pos + 1, pos + 1) == "-" then
			-- single-line comment; skip to newline
			local nl = text:find("\n", pos, true)
			pos = nl and nl + 1 or #text + 1
		else
			pos = pos + 1
		end
	end
	return tokens
end

local function strip_quotes(tok)
	return (tok:gsub("^`", ""):gsub("`$", ""))
end

-- Find the SQL statement that contains the cursor by scanning for ';'.
-- This treats the whole buffer as one statement if no semicolons present
-- (typical for dadbod-ui's New Query buffer).
local function current_statement(bufnr, cursor_lnum, cursor_col)
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
	-- Build an absolute offset to the cursor
	local cursor_offset = 0
	for i = 1, cursor_lnum - 1 do
		cursor_offset = cursor_offset + #lines[i] + 1 -- +1 for newline
	end
	cursor_offset = cursor_offset + cursor_col

	local text = table.concat(lines, "\n")

	-- Scan back from cursor for ; ignoring those inside strings/backticks (simplified)
	local stmt_start = 1
	for i = cursor_offset, 1, -1 do
		if text:sub(i, i) == ";" then
			stmt_start = i + 1
			break
		end
	end

	-- Scan forward from cursor for ;
	local stmt_end = #text
	local i = cursor_offset
	while i <= #text do
		if text:sub(i, i) == ";" then
			stmt_end = i - 1
			break
		end
		i = i + 1
	end

	return text:sub(stmt_start, stmt_end)
end

-- Position is determined by the last "scope-setting" keyword before cursor.
local function infer_position(tokens_before)
	for i = #tokens_before, 1, -1 do
		local lc = tokens_before[i]:lower()
		if KW_TABLE[lc] then return "table" end
		if KW_COLUMN[lc] then return "column" end
	end
	return "any"
end

-- Walk statement tokens, extracting tables (and aliases) from FROM/JOIN clauses.
local function extract_from_tables(tokens)
	local tables, aliases = {}, {}

	local function is_alias_candidate(tok)
		if tok == "," or tok == ";" or tok == "(" or tok == ")" or tok == "." or tok == "=" then
			return false
		end
		if KW_STOP[tok:lower()] then return false end
		if KW_TABLE[tok:lower()] then return false end
		if KW_COLUMN[tok:lower()] then return false end
		return true
	end

	local i = 1
	while i <= #tokens do
		local lc = tokens[i]:lower()
		local enters_table_list = false

		if lc == "from" or lc == "join" then
			enters_table_list = true
		elseif lc == "into" and i > 1 and tokens[i - 1]:lower() == "insert" then
			enters_table_list = true
		end

		if enters_table_list then
			i = i + 1
			while i <= #tokens do
				local tok = tokens[i]
				if KW_STOP[tok:lower()] or tok == ";" or tok == "(" or tok == ")" then
					break
				end
				if tok == "," then
					i = i + 1
				else
					local tbl = strip_quotes(tok)
					if tbl == "" then i = i + 1; goto continue end
					table.insert(tables, tbl)
					i = i + 1

					-- Optional alias
					if i <= #tokens then
						local nxt = tokens[i]
						if nxt:lower() == "as" and i + 1 <= #tokens then
							local alias = strip_quotes(tokens[i + 1])
							if alias ~= "" then aliases[alias] = tbl end
							i = i + 2
						elseif is_alias_candidate(nxt) then
							aliases[strip_quotes(nxt)] = tbl
							i = i + 1
						end
					end

					if i <= #tokens and tokens[i] == "," then
						i = i + 1
					else
						break
					end
				end
				::continue::
			end
		else
			i = i + 1
		end
	end

	return tables, aliases
end

function M.analyze(bufnr, line_before_cursor)
	local cursor = vim.api.nvim_win_get_cursor(0)
	local stmt = current_statement(bufnr, cursor[1], cursor[2])
	local stmt_tokens = tokenize(stmt)
	local before_tokens = tokenize(line_before_cursor)

	-- Qualifier: did the user just type "ident."?
	local qualifier = nil
	if #before_tokens >= 2 and before_tokens[#before_tokens] == "." then
		qualifier = strip_quotes(before_tokens[#before_tokens - 1])
	end

	local position
	if qualifier then
		position = "column"
	else
		position = infer_position(before_tokens)
	end

	local from_tables, alias_map = extract_from_tables(stmt_tokens)

	return {
		position = position,
		qualifier = qualifier,
		from_tables = from_tables,
		alias_map = alias_map,
	}
end

return M
