-- Table + column cache backed by async spanner-cli invocations.
--
-- Keyed by canonicalized db URL. Each cmp completion call is non-blocking:
-- if data is cached, we return immediately; otherwise we kick off a fetch
-- and the callback fires when results land.
--
-- The cloudspanner adapter's interactive() returns the spanner-cli base
-- command (possibly prefixed with ['env', 'KEY=val', ...]); we split that
-- into env + cmd so vim.system can apply the env without going through a
-- shell.

local M = {}

local entries = {}

local function ensure(db_url)
	if not entries[db_url] then
		entries[db_url] = {
			tables = nil,
			tables_pending = false,
			tables_callbacks = {},
			columns = {},
			columns_callbacks = {},
		}
	end
	return entries[db_url]
end

local function split_env(argv)
	local env, cmd = {}, {}
	local i = 1
	if argv[1] == "env" then
		i = 2
		while argv[i] and argv[i]:match("^[%w_]+=") do
			local k, v = argv[i]:match("^([%w_]+)=(.*)$")
			env[k] = v
			i = i + 1
		end
	end
	while i <= #argv do
		table.insert(cmd, argv[i])
		i = i + 1
	end
	return env, cmd
end

local function run_query(db_url, sql, callback)
	local ok, argv = pcall(vim.fn["db#adapter#cloudspanner#interactive"], db_url)
	if not ok or type(argv) ~= "table" or #argv == 0 then
		callback(nil, "adapter#interactive failed for " .. tostring(db_url))
		return
	end
	local env, cmd = split_env(argv)
	table.insert(cmd, "--table")
	table.insert(cmd, "--execute=" .. sql)

	local merged_env = vim.tbl_extend("force", vim.fn.environ(), env)

	vim.system(cmd, { env = merged_env, text = true }, function(result)
		vim.schedule(function()
			if result.code ~= 0 then
				callback(nil, result.stderr or ("exit " .. tostring(result.code)))
				return
			end
			callback(result.stdout or "", nil)
		end)
	end)
end

-- spanner-cli --table emits markdown-style tables. Return rows as
-- arrays of trimmed cell strings, header row excluded.
local function parse_table(text)
	local rows = {}
	local saw_header = false
	for line in text:gmatch("[^\n]+") do
		local trimmed_line = line:gsub("^%s+", ""):gsub("%s+$", "")
		if trimmed_line ~= "" and not trimmed_line:match("^+[%-+]+") then
			local parts = {}
			-- Cells between '|' separators
			for part in trimmed_line:gmatch("|([^|]*)") do
				table.insert(parts, (part:gsub("^%s+", ""):gsub("%s+$", "")))
			end
			if #parts >= 1 then
				if not saw_header then
					saw_header = true
				else
					table.insert(rows, parts)
				end
			end
		end
	end
	return rows
end

function M.get_tables(db_url, callback)
	local e = ensure(db_url)
	if e.tables then
		callback(e.tables)
		return
	end

	table.insert(e.tables_callbacks, callback)
	if e.tables_pending then return end
	e.tables_pending = true

	local sql = "SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES "
		.. "WHERE TABLE_SCHEMA = '' AND TABLE_CATALOG = '' ORDER BY TABLE_NAME"

	run_query(db_url, sql, function(stdout, err)
		local tables = {}
		if stdout then
			for _, row in ipairs(parse_table(stdout)) do
				if row[1] and row[1] ~= "" then
					table.insert(tables, row[1])
				end
			end
		end
		e.tables = tables
		e.tables_pending = false
		local cbs = e.tables_callbacks
		e.tables_callbacks = {}
		if err and #tables == 0 then
			vim.notify("[vim-dadbod-cloudspanner] table fetch failed: " .. err, vim.log.levels.WARN)
		end
		for _, cb in ipairs(cbs) do cb(tables) end
	end)
end

function M.get_columns(db_url, table_name, callback)
	local e = ensure(db_url)
	if e.columns[table_name] then
		callback(e.columns[table_name])
		return
	end

	local pending = e.columns_callbacks[table_name]
	if pending then
		table.insert(pending, callback)
		return
	end
	e.columns_callbacks[table_name] = { callback }

	local sql = "SELECT column_name FROM INFORMATION_SCHEMA.COLUMNS "
		.. "WHERE TABLE_NAME = '" .. table_name .. "' "
		.. "AND TABLE_SCHEMA = '' AND TABLE_CATALOG = '' "
		.. "ORDER BY ordinal_position"

	run_query(db_url, sql, function(stdout, err)
		local cols = {}
		if stdout then
			for _, row in ipairs(parse_table(stdout)) do
				if row[1] and row[1] ~= "" then
					table.insert(cols, row[1])
				end
			end
		end
		e.columns[table_name] = cols
		local cbs = e.columns_callbacks[table_name]
		e.columns_callbacks[table_name] = nil
		if err and #cols == 0 then
			vim.notify(
				"[vim-dadbod-cloudspanner] column fetch failed for " .. table_name .. ": " .. err,
				vim.log.levels.WARN
			)
		end
		for _, cb in ipairs(cbs) do cb(cols) end
	end)
end

function M.clear(db_url)
	if db_url then
		entries[db_url] = nil
	else
		entries = {}
	end
end

return M
