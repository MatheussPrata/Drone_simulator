---
name: project-map-sync
description: >-
  Mantém o arquivo PROJECT_MAP.md na raiz do projeto Drone Simulator sempre
  atualizado com a arquitetura real do repositório (arquivos, linhas, classes,
  enums, mapas, missões, rádios, cena 3D, catálogo OTA, workflows e testes).
  Use SEMPRE ao concluir alterações de código, adicionar/remover arquivos,
  criar mapas/missões/widgets ou antes de fazer commit.
---

# Skill — Sincronização do Mapa do Projeto (`PROJECT_MAP.md`)

Esta skill mantém o arquivo `PROJECT_MAP.md` na raiz do repositório sempre
alinhado com o código-fonte atual, economizando tempo de exploração em novas
sessões e garantindo documentação viva do projeto.

## Quando usar

- Sempre que concluir qualquer feature, refatoração ou correção relevante.
- Sempre que adicionar, renomear ou remover arquivos em `lib/`, `assets/`, `catalog/`, `test/` ou `.github/workflows/`.
- Sempre que o usuário pedir para atualizar ou consultar o mapeamento do projeto.
- Antes de fazer `git commit` / `git push`.

## Procedimento

1. Execute o script gerador na raiz do projeto:

```bash
python3 .agents/skills/project-map-sync/scripts/update_project_map.py
```

2. Verifique o diff gerado em `PROJECT_MAP.md` (`git diff --stat PROJECT_MAP.md`) para confirmar que novos módulos, classes, mapas, missões e testes foram refletidos corretamente.
3. Inclua `PROJECT_MAP.md` nos caminhos explícitos do `git commit` junto com as alterações da tarefa.

## O que o script atualiza automaticamente

- **Resumo quantitativo** (total de arquivos Dart em `lib/` e `test/`, linhas totais, assets e workflows).
- **Arquitetura por camada** (`lib/models`, `lib/simulation`, `lib/engine`, `lib/services`, `lib/ui`, `lib/widgets`, `lib/core`), listando cada arquivo com contagem de linhas e todas as `class` e `enum` declaradas.
- **Inventário de Mapas (`FlightMap`)**, **Tipos de Obstáculo (`ObstacleType`)**, **Tipos de Missão (`MissionKind`)** e **Rádios (`RadioCatalog`)** extraídos diretamente do código-fonte.
- **Cena 3D & Assets** (`assets/scene3d/index.html`, funções globais `window.*`, catálogo OTA `catalog/workshop_catalog.json`).
- **Workflows CI/CD** (`.github/workflows/`) e **Suíte de Testes** (`test/`).
