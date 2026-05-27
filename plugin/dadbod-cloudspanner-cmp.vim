" Prefetch tables when entering a cloudspanner-connected SQL buffer so the
" first completion isn't blocked on spanner-cli's startup latency.
"
" Source registration with nvim-cmp lives in the user's cmp config — call
" require('vim_dadbod_cloudspanner_completion').setup() after cmp.setup().

if exists('g:loaded_vim_dadbod_cloudspanner_completion_prefetch') | finish | endif
let g:loaded_vim_dadbod_cloudspanner_completion_prefetch = 1

augroup vim_dadbod_cloudspanner_completion_prefetch
  autocmd!
  autocmd FileType sql,dbout
        \ silent! lua require('vim_dadbod_cloudspanner_completion').prefetch()
augroup END
