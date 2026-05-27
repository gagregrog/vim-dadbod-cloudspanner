" Teach vim-dadbod-completion (kristijanhusak/vim-dadbod-completion) about the
" cloudspanner scheme so users get table and column completion in SQL buffers.
"
" The completion plugin keeps its scheme registry in a script-local dict
" (autoload/vim_dadbod_completion/schemas.vim: s:schemas) with no public
" extension API. We work around that by wrapping the lookup function: capture
" the original via funcref() (so redefining the name doesn't recurse) and
" return the cloudspanner schema when asked, delegating everything else.
"
" Helpers are globally-named (rather than script-local) because they are
" stored in a g:-scoped dict and called from another plugin's script context.
" Script-local funcrefs in that situation can be brittle; globals are bullet-
" proof.

if exists('g:loaded_dadbod_cloudspanner_completion') | finish | endif
let g:loaded_dadbod_cloudspanner_completion = 1

" ----------------------------------------------------------------------------
" Helpers (globally-named so funcrefs survive cross-script dict storage)
" ----------------------------------------------------------------------------

let s:base_column_query =
      \ "SELECT TABLE_NAME, COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS " .
      \ "WHERE TABLE_SCHEMA = '' AND TABLE_CATALOG = ''"

function! DadbodCloudspannerCompletionTableColumnQuery(table) abort
  return s:base_column_query . " AND TABLE_NAME = '" . a:table . "'"
endfunction

function! DadbodCloudspannerCompletionShouldQuote(val) abort
  if empty(trim(a:val))
    return 0
  endif
  " Backtick anything that isn't plain snake_case.
  return a:val !~# '^[a-z_][a-z0-9_]*$'
endfunction

" spanner-cli --table emits markdown-style tables:
"   +-------+--------+
"   | TABLE | COLUMN |
"   +-------+--------+
"   | foo   | bar    |
"   +-------+--------+
" Skip border rows and the header row; return [[table, column], ...].
function! DadbodCloudspannerCompletionParseColumns(list) abort
  let result = []
  let saw_header = 0
  for line in a:list
    if empty(trim(line)) || line =~# '^\s*+[-+]\+'
      continue
    endif
    let parts = filter(map(split(line, '|'), 'trim(v:val)'), '!empty(v:val)')
    if len(parts) < 2
      continue
    endif
    if !saw_header
      let saw_header = 1
      continue
    endif
    call add(result, [parts[0], parts[1]])
  endfor
  return result
endfunction

function! DadbodCloudspannerCompletionParseCount(list) abort
  for line in reverse(copy(a:list))
    if empty(trim(line)) || line =~# '^\s*+'
      continue
    endif
    let parts = filter(map(split(line, '|'), 'trim(v:val)'), '!empty(v:val)')
    if !empty(parts) && parts[0] =~# '^\d\+$'
      return str2nr(parts[0])
    endif
  endfor
  return 0
endfunction

let g:dadbod_cloudspanner_completion_scheme = {
      \ 'args': ['--table', '--execute'],
      \ 'column_query': s:base_column_query . " ORDER BY COLUMN_NAME ASC",
      \ 'count_column_query':
      \   "SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS " .
      \   "WHERE TABLE_SCHEMA = '' AND TABLE_CATALOG = ''",
      \ 'table_column_query': function('DadbodCloudspannerCompletionTableColumnQuery'),
      \ 'quote': ['`', '`'],
      \ 'should_quote': function('DadbodCloudspannerCompletionShouldQuote'),
      \ 'column_parser': function('DadbodCloudspannerCompletionParseColumns'),
      \ 'count_parser': function('DadbodCloudspannerCompletionParseCount'),
      \ }

" ----------------------------------------------------------------------------
" Lazy override
" ----------------------------------------------------------------------------

let s:override_installed = 0

function! s:install_completion_override() abort
  if s:override_installed
    return
  endif

  silent! call vim_dadbod_completion#schemas#get('')

  if !exists('*vim_dadbod_completion#schemas#get')
    return
  endif

  " funcref() captures the implementation by reference, so redefining the
  " name below doesn't recurse.
  let g:dadbod_cloudspanner_original_schemas_get =
        \ funcref('vim_dadbod_completion#schemas#get')

  function! vim_dadbod_completion#schemas#get(scheme) abort
    if a:scheme ==# 'cloudspanner'
      return g:dadbod_cloudspanner_completion_scheme
    endif
    return g:dadbod_cloudspanner_original_schemas_get(a:scheme)
  endfunction

  let s:override_installed = 1
endfunction

augroup dadbod_cloudspanner_completion_override
  autocmd!
  autocmd FileType sql,mysql,plsql,dbout call s:install_completion_override()
augroup END
