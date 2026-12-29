# Pandoc editor resources

Edit QuickTeX expansions in `~/.pandoc/snippets/quicktex_dict.vim`.
Neovim's Pandoc ftplugin sources this file. Zettlr-Pandoc reads the same
file through headless Neovim. The Neovim Stow package in dotfiles pins the
QuickTeX plugin that evaluates it.

The other shared inputs are `snippets.code-snippets` for structured
snippets and `../completions/prose.txt` for prose completions. Restore
this checkout at `~/.pandoc` before provisioning either editor.

Vim's TeX shortcuts use `quicktex_vim.vim`, which loads the shared dictionary
and applies the Vim bindings. The UltiSnips collection in `markdown.snippets`
and CoC's `coc/markdown.snippets` have different expansions for some of the
same triggers. Link the latter to `~/.config/coc/ultisnips/markdown.snippets`.
Vim reads its spelling and completion vocabulary from
`~/.pandoc/dictionaries/mathdict.utf-8.add`.
