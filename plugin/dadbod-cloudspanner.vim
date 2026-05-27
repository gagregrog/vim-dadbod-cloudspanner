" Default vim-dadbod-ui table helpers for the cloudspanner scheme.
"
" When you expand a table in the dadbod-ui drawer, these queries are available
" as helpers. Use INFORMATION_SCHEMA to introspect the schema.
" User overrides via g:db_ui_table_helpers.cloudspanner win.

if exists('g:loaded_dadbod_cloudspanner') | finish | endif
let g:loaded_dadbod_cloudspanner = 1

if !exists('g:db_ui_table_helpers')
  let g:db_ui_table_helpers = {}
endif

let s:fk_query =
      \ "SELECT tc.constraint_name, kcu.column_name, " .
      \ "ccu.table_name AS references_table, ccu.column_name AS references_column " .
      \ "FROM information_schema.table_constraints AS tc " .
      \ "JOIN information_schema.key_column_usage AS kcu " .
      \ "  ON tc.constraint_name = kcu.constraint_name " .
      \ "JOIN information_schema.constraint_column_usage AS ccu " .
      \ "  ON ccu.constraint_name = tc.constraint_name " .
      \ "WHERE tc.constraint_type = 'FOREIGN KEY' AND tc.table_name = '{table}'"

let s:defaults = {
      \ 'List': 'SELECT * FROM `{table}` LIMIT 200',
      \ 'Columns': "SELECT column_name, spanner_type, is_nullable, column_default " .
      \             "FROM information_schema.columns " .
      \             "WHERE table_name = '{table}' ORDER BY ordinal_position",
      \ 'Indexes': "SELECT index_name, index_type, is_unique, is_null_filtered " .
      \            "FROM information_schema.indexes " .
      \            "WHERE table_name = '{table}' AND index_type != 'PRIMARY_KEY'",
      \ 'Primary Keys': "SELECT column_name, ordinal_position " .
      \                 "FROM information_schema.index_columns " .
      \                 "WHERE table_name = '{table}' AND index_name = 'PRIMARY_KEY' " .
      \                 "ORDER BY ordinal_position",
      \ 'Foreign Keys': s:fk_query,
      \ 'Count': "SELECT COUNT(*) FROM `{table}`",
      \ 'Sample': "SELECT * FROM `{table}` LIMIT 10",
      \ }

" User-supplied helpers override the defaults entry by entry.
let g:db_ui_table_helpers.cloudspanner = extend(
      \ copy(s:defaults),
      \ get(g:db_ui_table_helpers, 'cloudspanner', {})
      \ )
