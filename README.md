# I use vim btw

> This is my personal Neovim configuration.

## 📸 Screenshots
![image](https://github.com/user-attachments/assets/51687705-60d9-4357-ae4b-be5407762fdf)
![image](https://github.com/user-attachments/assets/74368ae1-2407-4155-8916-04133156105a)

## Pre-requisites

Neovim 0.12+. Plugins are pinned in `lazy-lock.json` (`:Lazy restore` reproduces them).

Language servers and formatters are installed on `PATH` (no Mason):

```bash
brew install lua-language-server marksman gopls pyright vscode-langservers-extracted stylua
npm install -g typescript@7 prettier tree-sitter-cli  # TypeScript 7+ includes the language server (`tsc --lsp`)
# clangd ships with the Xcode command line tools
```
