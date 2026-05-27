-- SQL-aware nvim-cmp source for cloudspanner buffers.
--
-- Returns context-appropriate completions:
--   - After FROM/JOIN/UPDATE/INTO  -> tables only
--   - After SELECT/WHERE/SET/ON/BY -> columns scoped to in-scope FROM tables
--                                     (or all tables' columns if none parsed)
--                                     plus aliases
--   - After "alias." or "table."   -> columns of that table only
--   - Otherwise                    -> tables + keywords (+ columns if FROM in scope)
--
-- Data layer is cache.lua; SQL parsing is context.lua.

local cache = require("vim_dadbod_cloudspanner_completion.cache")
local context = require("vim_dadbod_cloudspanner_completion.context")
local keywords = require("vim_dadbod_cloudspanner_completion.keywords")

local CIK = vim.lsp.protocol.CompletionItemKind

local M = {}

local source = {}
source.__index = source

function source.new()
	return setmetatable({}, source)
end

function source:get_debug_name() return "vim-dadbod-cloudspanner-completion" end

function source:get_trigger_characters() return { ".", "`" } end

function source:is_available()
	local ft = vim.bo.filetype
	if ft ~= "sql" and ft ~= "dbout" then return false end
	local db = vim.b.db
	return type(db) == "string" and db:match("^cloudspanner://") ~= nil
end

local function table_items(names)
	local out = {}
	for _, name in ipairs(names) do
		table.insert(out, { label = name, kind = CIK.Class, detail = "table" })
	end
	return out
end

local function alias_items(alias_map)
	local out = {}
	for alias, tbl in pairs(alias_map) do
		table.insert(out, { label = alias, kind = CIK.Variable, detail = "alias for " .. tbl })
	end
	return out
end

local function keyword_items()
	local out = {}
	for _, kw in ipairs(keywords) do
		table.insert(out, { label = kw, kind = CIK.Keyword })
	end
	return out
end

-- Collect columns for a set of tables in parallel; calls `done(items)` once
-- all per-table fetches have completed (or returned from cache).
local function collect_columns(db_url, tables, done)
	if #tables == 0 then done({}) return end
	local items = {}
	local pending = #tables
	for _, t in ipairs(tables) do
		cache.get_columns(db_url, t, function(cols)
			for _, col in ipairs(cols) do
				table.insert(items, { label = col, kind = CIK.Field, detail = t })
			end
			pending = pending - 1
			if pending == 0 then done(items) end
		end)
	end
end

function source:complete(params, callback)
	local db_url = vim.b.db
	if type(db_url) ~= "string" or not db_url:match("^cloudspanner://") then
		callback({ items = {}, isIncomplete = false })
		return
	end

	local bufnr = vim.api.nvim_get_current_buf()
	local line = params.context.cursor_before_line
	local ctx = context.analyze(bufnr, line)

	-- Resolve qualifier through alias map (so "os." → organization_subscriptions columns).
	if ctx.qualifier then
		local target = ctx.alias_map[ctx.qualifier] or ctx.qualifier
		cache.get_columns(db_url, target, function(cols)
			local items = {}
			for _, col in ipairs(cols) do
				table.insert(items, { label = col, kind = CIK.Field, detail = target })
			end
			callback({ items = items, isIncomplete = false })
		end)
		return
	end

	-- Tables list — always needed for "table"/"any"; fetch first.
	cache.get_tables(db_url, function(all_tables)
		if ctx.position == "table" then
			callback({ items = table_items(all_tables), isIncomplete = false })
			return
		end

		if ctx.position == "column" then
			-- Columns scoped to FROM tables if any were parsed; fall back to all.
			local scope = #ctx.from_tables > 0 and ctx.from_tables or all_tables
			collect_columns(db_url, scope, function(col_items)
				local items = col_items
				for _, it in ipairs(alias_items(ctx.alias_map)) do
					table.insert(items, it)
				end
				callback({ items = items, isIncomplete = false })
			end)
			return
		end

		-- "any" position: tables + keywords + (FROM-scoped columns) + aliases
		local items = table_items(all_tables)
		for _, it in ipairs(keyword_items()) do table.insert(items, it) end
		for _, it in ipairs(alias_items(ctx.alias_map)) do table.insert(items, it) end

		if #ctx.from_tables > 0 then
			collect_columns(db_url, ctx.from_tables, function(col_items)
				for _, it in ipairs(col_items) do table.insert(items, it) end
				callback({ items = items, isIncomplete = false })
			end)
		else
			callback({ items = items, isIncomplete = false })
		end
	end)
end

-- Public API ----------------------------------------------------------------

function M.new() return source.new() end

-- Register the source with nvim-cmp. Idempotent; safe to call repeatedly.
local registered = false
function M.setup()
	if registered then return true end
	local ok, cmp = pcall(require, "cmp")
	if not ok or type(cmp.register_source) ~= "function" then return false end
	cmp.register_source("vim-dadbod-cloudspanner-completion", source.new())
	registered = true
	return true
end

-- Warm the table cache for the current (or given) buffer so the first
-- completion request doesn't pay the spanner-cli round-trip latency.
function M.prefetch(bufnr)
	bufnr = bufnr or vim.api.nvim_get_current_buf()
	local db_url = vim.b[bufnr].db
	if type(db_url) ~= "string" or not db_url:match("^cloudspanner://") then return end
	cache.get_tables(db_url, function() end)
end

function M.clear_cache(db_url) cache.clear(db_url) end

return M
