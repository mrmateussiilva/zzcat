# zzcat

Alternativa ao `cat` e ao [bat](https://github.com/sharkdp/bat), escrita em Zig.
Quando a saída vai para o terminal, mostra o arquivo com números de linha e
cores. Quando vai para outro programa ou para um arquivo, os bytes passam
intactos, como no `cat`.

Feito para Linux.

## Instalação

É preciso o Zig **0.17.1**. Com o [mise](https://mise.jdx.dev), a versão certa já
está no `mise.toml`:

```sh
git clone https://github.com/mrmateussiilva/zzcat
cd zzcat
mise install
zig build -Doptimize=ReleaseSafe --prefix ~/.local
```

O binário vai para `~/.local/bin/zzcat`, que precisa estar no `PATH`. Não há
bibliotecas externas. O `less` é usado para paginar; sem ele, a saída vai direto
para o terminal.

## Uso

```sh
zzcat src/main.zig
zzcat -r 10:20 notas.md
curl -s https://example.com | zzcat -l json
```

Sem arquivo, ou com `-`, lê a entrada padrão.

| Opção | Efeito |
|---|---|
| `-n`, `--number` | numera as linhas, mesmo em pipe |
| `-p`, `--plain` | sem cabeçalho, números nem cores |
| `-b`, `--number-nonblank` | numera só as linhas não vazias |
| `-s`, `--squeeze-blank` | junta linhas vazias seguidas em uma |
| `-v`, `--show-nonprinting` | mostra bytes de controle como `^X` e `M-x` |
| `-E`, `--show-ends` | marca o fim de cada linha com `$` |
| `-T`, `--show-tabs` | mostra tabs como `^I` |
| `-A`, `--show-all` | o mesmo que `-vET` |
| `-e` / `-t` | o mesmo que `-vE` / `-vT` |
| `-r`, `--lines A:B` | só as linhas de A até B (`A:`, `:B` ou `A`) |
| `-l`, `--lang NOME` | força a linguagem do realce |
| `-P`, `--no-pager` | não usa o `less` |
| `--color auto\|always\|never` | quando usar cores |
| `-h` / `-V` | ajuda / versão |

As opções curtas e longas do GNU `cat` funcionam como nele. Com `-v`, `-E` ou
`-T` (e `-A`, `-e`, `-t`), a saída é a do `cat`, sem cabeçalho nem cores.

A variável `NO_COLOR` desliga as cores.

## Linguagens com realce

Zig, Rust, C, C++, Go, JavaScript, TypeScript, Java, Kotlin, Python, shell,
Ruby, Lua, SQL, JSON, YAML, TOML, INI, Makefile, Dockerfile, CSS, Markdown e
diff.

A linguagem é escolhida pelo nome ou extensão do arquivo, ou pela linha `#!`.
As cores são as 16 do terminal, então seguem o tema dele.

## Comportamento no terminal

- Arquivos binários não são despejados; use `-p` para isso.
- Cores ANSI que já estejam no arquivo são mantidas. Outras sequências de
  controle aparecem como texto (`^[`), para o arquivo não comandar o terminal.
- `zzcat a >> a` é recusado, para o arquivo não crescer sem parar.

## Limitações

- O realce é feito linha a linha por regras simples, menos preciso que o do
  `bat`.
- Não há temas nem marcas de alteração do git na margem.

## Desenvolvimento

```sh
zig build run -- src/main.zig
zig build test
zig fmt src build.zig
```

| Arquivo | Responsabilidade |
|---|---|
| `src/main.zig` | opções, leitura, saída e paginação |
| `src/highlight.zig` | realce de sintaxe e escrita segura no terminal |

## Licença

[MIT](LICENSE)
