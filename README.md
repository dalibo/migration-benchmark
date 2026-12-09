# migbench

Banc d'essai comparant des outils de migration Oracle vers PostgreSQL :
[ora2pg](https://ora2pg.darold.net/),
[credativ-pg-migrator](https://github.com/credativ/credativ-pg-migrator) et
PostgreSQL Migrator (pgm).

Chaque outil migre le même jeu de données Oracle (`XTRA.BIG*`) vers
PostgreSQL ; on mesure temps, ressources, erreurs et fidélité du résultat.


## Prérequis

- [uv](https://docs.astral.sh/uv/)
- Docker avec Compose


## Démarrage

``` console
$ uv sync
$ uv run migbench --version
```


## Développement

`bin/lint` vérifie le Python (ruff) et le bash (shfmt, shellcheck) ;
`bin/lint --fix` applique les corrections automatiques. Les outils sont des
dépendances de développement installées par `uv sync`. Le style est décrit
dans `.editorconfig`.

`uv run pytest` lance les tests unitaires. La CI GitHub Actions exécute le
lint et les tests à chaque push.


## Organisation

```
compose.yaml                 Oracle Free, PostgreSQL 18, réseau bench
src/migbench/                orchestration, vérification, rapport
dataset/                     DDL, générateur, empreintes attendues
images/<outil>/              image et script d'étapes de chaque outil
configs/<outil>/<config>/    configurations par défaut et réglées
results/                     sorties des campagnes (ignoré par git)
tests/                       tests Python et bats
```
