# Pandoc editor resources

Edit QuickTeX expansions in `~/.pandoc/snippets/quicktex_dict.vim`.
Neovim's Pandoc ftplugin sources this file. Zettlr-Pandoc reads the same
file through headless Neovim. The Neovim Stow package in dotfiles pins the
QuickTeX plugin that evaluates it.

The other shared inputs are `snippets.code-snippets` for structured
snippets and `../completions/prose.txt` for prose completions. Restore
this checkout at `~/.pandoc` before provisioning either editor.
