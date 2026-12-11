# Workflows reutilizáveis da JMA Informática

Workflows de CI, versão, imagem GHCR e instalador MSI para os repositórios privados da organização. O repositório chamador cola um workflow curto e aponta para cá:

```yaml
uses: JMAInformatica/.github/.github/workflows/<arquivo>@v1
```

`v1` é uma tag móvel: uma mudança compatível entra na `main` e a tag avança para ela (`git tag -f v1 && git push -f origin v1`). Mudança que quebra chamador vira `v2`, e os repos migram no seu tempo. Chamar por `@main` faz todo push aqui mudar o CI dos repos sem PR neles. Dentro destes workflows, cada action externa fica pinada por SHA com a versão em comentário, e o Dependabot deste repositório propõe as atualizações.

A versão é decidida uma vez por execução. Imagem e MSI só publicam.

## Antes do primeiro uso

### 1. Liberar estes workflows para a organização

No repositório `JMAInformatica/.github`:

**Settings → Actions → General → Access** (no fim da página)

Selecione **Accessible from repositories in the 'JMAInformatica' organization** e salve.

Sem isso, um repositório privado não consegue chamar `workflow_call` de outro repositório privado.

Nos repositórios chamadores, em **Settings → Actions → General**:

- **Actions permissions**: permitir actions e reusable workflows da organização.
- **Workflow permissions**: o `GITHUB_TOKEN` precisa aceitar as `permissions` do workflow (`contents: write` para a tag e o release, `packages: write` para o GHCR). Se a organização travar o token em somente leitura, a tag não é criada.

O push da tag usa o `GITHUB_TOKEN`. Um push feito por esse token não dispara outro workflow, então a tag diária não entra em loop. Não substitua esse push por um PAT.

### 2. Manter o pacote privado

O primeiro push cria o pacote em `ghcr.io` ligado ao repositório. Confirme na página do pacote que a visibilidade continua **privada**. O mesmo vale para a configuração da organização em Packages: visibilidade padrão privada.

A tag `edge` anda a cada push na branch padrão. Pacote público publicaria esse build diário.

Provenance sai em `mode=max`. O pacote privado é o que impede esse metadado de build de ficar público. Argumento de build é dado público: o workflow recusa `build-args` cujo nome termina em `token`, `password`, `secret`, `private_key` ou `api_key`.

## Esquema de versão

Fuso de todas as datas: **America/Fortaleza**. Um push às 22:00 em Fortaleza continua no dia local, mesmo que o runner esteja em UTC.

### Diária, a cada push na branch padrão

Formato `vAAAA.M.D.N`, sem zero à esquerda:

| Push | Tag git | Versão de marketing |
| --- | --- | --- |
| 1º de 5 de janeiro de 2026 | `v2026.1.5.1` | `2026.1.5.1` |
| 2º no mesmo dia | `v2026.1.5.2` | `2026.1.5.2` |
| 1º de 9 de agosto de 2026 | `v2026.8.9.1` | `2026.8.9.1` |

`N` começa em 1 e é o maior `N` já usado naquele dia, mais um. A conta lê as tags `vAAAA.M.D.*` que já existem. O job de versão usa `concurrency` no repositório (`cancel-in-progress: false`), então dois pushes no mesmo dia esperam a vez. Se mesmo assim a tag perder a corrida, o job busca o próximo `N`.

Há no máximo 99 builds por dia. O centésimo falha. `N` maior que 99 faria `dia * 100 + N` colidir com o dia seguinte.

A tag é anotada e aponta para o commit do workflow. Reexecutar o mesmo run reutiliza a tag em vez de gastar outro `N`.

### Final, sob demanda

Duas portas de entrada:

- `workflow_dispatch` com `bump` em `patch`, `minor` ou `major`, na branch padrão. Sem versão final anterior, `major` produz `1.0.0`, `minor` produz `0.1.0` e `patch` produz `0.0.1`.
- Push de uma tag `vX.Y.Z` já criada (exatamente três números, major menor que 100). Uma tag com major maior ou igual a 100, como `v2026.1.5`, não é final: o bump e a final anterior das notas ignoram ela. O calendário continua em `vAAAA.M.D.N`.

A final também reserva o `N` do dia, numa segunda tag `vAAAA.M.D.N`. Assim o próximo daily não reutiliza o mesmo ProductVersion. A tag que o usuário vê, e a do GitHub Release, é `vX.Y.Z`.

O release final leva notas geradas desde a final anterior (`gh release create --generate-notes`). O diário não abre release por si; o workflow de MSI abre o pre-release quando há instalador.

## ProductVersion e MajorUpgrade

O Windows Installer compara `major.minor.build`. Os limites são major ≤ 255, minor ≤ 255 e build ≤ 65535. O quarto campo é ignorado na atualização.

| Build | Versão de marketing | ProductVersion |
| --- | --- | --- |
| `v2026.1.5.1` diário | `2026.1.5.1` | `26.1.501` |
| `v2026.1.5.2` diário | `2026.1.5.2` | `26.1.502` |
| `v1.0.0` final, ainda em 5 de janeiro | `1.0.0` | `26.1.503` |
| `v2026.1.6.1` diário | `2026.1.6.1` | `26.1.601` |
| `v1.1.0` final em 2 de fevereiro, 1º build do dia | `1.1.0` | `26.2.201` |
| `v2026.12.31.1` | `2026.12.31.1` | `26.12.3101` |
| `v2027.1.1.1` | `2027.1.1.1` | `27.1.101` |

A fórmula, para os dois canais, é:

```text
ProductVersion = (ano % 100).(mês).(dia * 100 + N)
```

`26.1.502` é maior que `26.1.501`, `26.2.101` é maior que `26.1.3101` (o mês é o minor) e `27.1.101` é maior que `26.12.3101`. Com `N` de 1 a 99, cada par dia+N gera um build único.

A versão de marketing (`1.2.0` ou `2026.1.5.2`) é o que a pessoa vê: tag da imagem, título do release, nome do arquivo MSI e nome do produto. O MajorUpgrade olha só o ProductVersion. Um único contador de calendário faz o instalador mais novo substituir o anterior, diário ou final.

Usar `1.0.0` como ProductVersion quebraria essa ordem: o major 1 fica atrás de qualquer build de 2026, cujo major já é 26. O Windows recusaria instalar a final por cima do diário. O sentido inverso também ficaria torto: um diário de janeiro pareceria mais novo que uma final `2.0.0`.

Consequências práticas:

- Em Aplicativos e recursos, a coluna de versão mostra `26.1.503`. O nome do produto carrega o número de marketing, por exemplo `TrackOrbit 1.0.0`.
- Um diário publicado depois de uma final tem ProductVersion maior. Instalado por cima, ele substitui a final. O build mais recente ganha. A final estável é o release normal; o diário é pre-release.
- A sequência é monotônica de 2001-01-01 a 2099-12-31. Em 2100 o major voltaria a 0.
- Não troque o `UpgradeCode` do produto. É ele que amarra o upgrade.
- Máquina que já recebeu um MSI `26.x` não volta para um ProductVersion `1.x`. O caminho é para a frente.
- MSI antigo `1.x` recebe este upgrade, porque 26 é maior que 1.

O WiX recebe as duas variáveis. O comando de build roda em Git Bash, com `PRODUCT_VERSION` e `MARKETING_VERSION` no ambiente.

```xml
<Project Sdk="WixToolset.Sdk/5.*">
  <PropertyGroup>
    <ProductVersion Condition="'$(ProductVersion)' == ''">0.0.1</ProductVersion>
    <MarketingVersion Condition="'$(MarketingVersion)' == ''">0.0.0</MarketingVersion>
    <DefineConstants>ProductVersion=$(ProductVersion);MarketingVersion=$(MarketingVersion)</DefineConstants>
  </PropertyGroup>
</Project>
```

```xml
<Package Name="TrackOrbit $(var.MarketingVersion)"
         Version="$(var.ProductVersion)"
         Manufacturer="JMA Informática"
         UpgradeCode="00000000-0000-0000-0000-000000000000">
  <MajorUpgrade DowngradeErrorMessage="Uma versão mais nova já está instalada." />
</Package>
```

Mantenha o `UpgradeCode` que o produto já usa. O trecho acima só mostra o lugar dele.

## Runner

`version.yml`, `docker-publish.yml` e os CIs por stack aceitam o input opcional `runs-on`. Quem não envia o input roda no runner self-hosted com as labels `self-hosted`, `linux` e `x64`, que não consome minutos do Actions. `msi-release.yml` compila no `windows-latest` hospedado e só roda em tag ou sob demanda. O valor é JSON e o workflow aplica `fromJSON` em `runs-on`. Uma string escolhe uma label. Uma lista exige um runner com todas as labels.

| Chamada em `with:` | Runner |
| --- | --- |
| input omitido | `self-hosted`, `linux` e `x64` |
| `runs-on: '"self-hosted"'` | label `self-hosted` |
| `runs-on: '"ubuntu-latest"'` | runner hospedado do GitHub (consome minutos) |
| `runs-on: '["self-hosted", "linux"]'` | labels `self-hosted` e `linux` |

Aspas simples por fora, JSON com aspas duplas por dentro. `self-hosted` sem aspas não é JSON e o `fromJSON` falha. `docker-publish.yml` repassa o mesmo valor ao `version.yml` interno. Quando o chamador calcula a versão num job separado, os dois `uses` precisam receber `runs-on`.

```yaml
jobs:
  version:
    permissions:
      contents: write
    uses: JMAInformatica/.github/.github/workflows/version.yml@v1
    with:
      bump: ${{ inputs.bump }}
      runs-on: '"self-hosted"'

  publish:
    needs: version
    permissions:
      contents: write
      packages: write
      id-token: write
    uses: JMAInformatica/.github/.github/workflows/docker-publish.yml@v1
    with:
      runs-on: '"self-hosted"'
      dockerfile: Dockerfile
      version: ${{ needs.version.outputs.version }}
      channel: ${{ needs.version.outputs.channel }}
```

O cache `type=gha` não muda com o runner.

## `version.yml`

Calcula a versão, cria a tag anotada e, na final, abre o GitHub Release.

```yaml
jobs:
  version:
    permissions:
      contents: write
    uses: JMAInformatica/.github/.github/workflows/version.yml@v1
    with:
      bump: ${{ inputs.bump }}
```

### Inputs

| Input | Obrigatório | Padrão | Função |
| --- | --- | --- | --- |
| `bump` | não | vazio | `major`, `minor` ou `patch`. Vazio no push da branch padrão (diária) e no push de `vX.Y.Z`. |
| `tag` | não | vazio | Tag final explícita, com ou sem `v`. Não combine com `bump`. |
| `runs-on` | não | `["self-hosted", "linux", "x64"]` | JSON do runner. Veja [Runner](#runner). |

No push de `vX.Y.Z`, deixe `bump` e `tag` vazios. O workflow reconhece a tag pelo ref.

### Outputs

| Output | Exemplo diário | Exemplo final |
| --- | --- | --- |
| `version` | `2026.1.5.2` | `1.2.0` |
| `marketing_version` | `2026.1.5.2` | `1.2.0` |
| `tag` | `v2026.1.5.2` | `v1.2.0` |
| `date_tag` | `v2026.1.5.2` | `v2026.1.5.3` |
| `channel` | `daily` | `final` |
| `product_version` | `26.1.502` | `26.1.503` |
| `build_date` | `2026.1.5` | `2026.1.5` |
| `build_number` | `2` | `3` |
| `sha` | SHA completo | SHA completo |
| `sha_short` | 7 caracteres | 7 caracteres |
| `previous_final_tag` | vazio | `v1.1.0` ou vazio |

## `docker-publish.yml`

Publica em `ghcr.io` com cache `type=gha`, labels OCI (metadata-action v5), SBOM, provenance `mode=max` (build-push-action v6) e assinatura keyless do cosign (`id-token: write`). O login usa `GITHUB_TOKEN`. Nenhum segredo entra no build.

Se `test-command` vier preenchido, o workflow constrói `linux/amd64`, carrega a imagem local (sem atestação, porque o daemon não carrega provenance) e roda o comando com `$IMAGE=jma-test:local`. Falha no teste cancela o push. O push seguinte reaproveita o cache e grava SBOM e provenance. `platforms` precisa incluir `linux/amd64` quando há teste.

### Tags da imagem

| Canal | Tags |
| --- | --- |
| diário | `AAAA.M.D.N`, `edge`, `sha-xxxxxxx` |
| final | `X.Y.Z`, `X.Y`, `X`, `latest` |

`latest` só existe na final. `edge` só existe no diário.

### Inputs

| Input | Obrigatório | Padrão | Função |
| --- | --- | --- | --- |
| `dockerfile` | sim | | Caminho do Dockerfile. |
| `context` | não | `.` | Contexto do build. |
| `image` | não | `ghcr.io/<owner>/<repo>` em minúsculas | Precisa ser `ghcr.io/<owner>/<nome>`. |
| `target` | não | vazio | Estágio do Dockerfile. |
| `build-args` | não | vazio | Linhas `KEY=VALUE`. Sem segredo. |
| `nuget-auth` | não | `false` | `true` expõe o segredo BuildKit `nuget_token` (o `GITHUB_TOKEN` do chamador) para restaurar pacotes privados do GitHub Packages. Nunca vira build-arg. |
| `platforms` | não | `linux/amd64` | Lista separada por vírgula. |
| `test-command` | não | vazio | Bash executado antes do push. `$IMAGE` aponta para a imagem local. |
| `version` | não | vazio | Versão já calculada, sem `v`. Obrigatória na matriz, junto com `channel`. |
| `channel` | não | vazio | `daily` ou `final` quando `version` vem de fora. |
| `bump` | não | vazio | Encaminhado ao cálculo interno quando `version` está vazio. |
| `runs-on` | não | `["self-hosted", "linux", "x64"]` | JSON do runner do build e do cálculo interno. Veja [Runner](#runner). |

### Pacotes NuGet privados (`nuget-auth`)

Com `nuget-auth: true`, os dois builds recebem o segredo `nuget_token` e o passo `test-command` recebe `NUGET_GITHUB_TOKEN` no ambiente. O token é o `github.token` do chamador, com as permissões do job (`packages: write` inclui leitura). Pacote de outro repositório exige que o pacote conceda acesso de leitura a este repositório. Ausente, nada muda.

No Dockerfile o token só existe dentro do `RUN`. Nunca use `ARG`, `ENV` nem `nuget.config` com valor literal. Todo passo que restaura precisa do mesmo `--mount`, ou use `--no-restore` depois do restore autenticado:

```dockerfile
RUN --mount=type=secret,id=nuget_token,required=true \
    NUGET_GITHUB_TOKEN="$(cat /run/secrets/nuget_token)" dotnet restore
RUN dotnet publish --no-restore -c Release -o /app
```

O `nuget.config` referencia `%NUGET_GITHUB_TOKEN%` como senha da fonte `https://nuget.pkg.github.com/<owner>/index.json`.

No `test-command`, não imprima `NUGET_GITHUB_TOKEN` (nem `env`/`set -x`): o mascaramento do Actions só cobre o valor literal.

### Outputs

| Output | Conteúdo |
| --- | --- |
| `image` | Nome sem tag, por exemplo `ghcr.io/jmainformatica/biblia_sagrada`. |
| `digest` | Digest publicado (`sha256:...`). |
| `tags` | Referências completas, uma por linha. |
| `version` | Versão de marketing sem `v`. |
| `channel` | `daily` ou `final`. |

Cache de cada imagem usa um scope próprio (nome + target), para uma matriz não misturar camadas.

Conferir a assinatura:

O SAN do certificado keyless é o workflow reutilizável (`job_workflow_ref` deste arquivo), não o workflow do repositório que publicou a imagem. A extensão de repositório do certificado é o chamador. Troque `<repo>` por esse repositório, por exemplo `ByllOps`.

```bash
cosign verify \
  --certificate-identity-regexp '^https://github.com/JMAInformatica/\.github/\.github/workflows/docker-publish\.yml@.*' \
  --certificate-oidc-issuer 'https://token.actions.githubusercontent.com' \
  --certificate-github-workflow-repository 'JMAInformatica/<repo>' \
  ghcr.io/jmainformatica/<repo>@<digest>
```

### Uma imagem

Arquivo pronto: [`examples/docker-single.yml`](examples/docker-single.yml).

```yaml
name: Publicar imagem

on:
  push:
    branches: [main]
    tags: ["v*.*.*"]
  workflow_dispatch:
    inputs:
      bump:
        description: Incremento da versão final
        required: true
        type: choice
        default: patch
        options: [patch, minor, major]

permissions:
  contents: write
  packages: write
  id-token: write

jobs:
  publish:
    uses: JMAInformatica/.github/.github/workflows/docker-publish.yml@v1
    with:
      dockerfile: Dockerfile
      context: .
      bump: ${{ inputs.bump }}
```

Troque `main` se a branch padrão for outra. O `workflow_dispatch` também precisa ser disparado nela.

### Várias imagens

A versão sai de um job só. A matriz recebe `version` e `channel`. Arquivo pronto: [`examples/docker-matrix.yml`](examples/docker-matrix.yml).

```yaml
jobs:
  version:
    permissions:
      contents: write
    uses: JMAInformatica/.github/.github/workflows/version.yml@v1
    with:
      bump: ${{ inputs.bump }}

  image:
    needs: version
    permissions:
      contents: write
      packages: write
      id-token: write
    strategy:
      fail-fast: false
      matrix:
        include:
          - image: ghcr.io/jmainformatica/saleorbit-api
            dockerfile: src/Api/Dockerfile
            context: .
          - image: ghcr.io/jmainformatica/saleorbit-web
            dockerfile: web/Dockerfile
            context: web
            target: runner
    uses: JMAInformatica/.github/.github/workflows/docker-publish.yml@v1
    with:
      version: ${{ needs.version.outputs.version }}
      channel: ${{ needs.version.outputs.channel }}
      image: ${{ matrix.image }}
      dockerfile: ${{ matrix.dockerfile }}
      context: ${{ matrix.context }}
      target: ${{ matrix.target }}
```

O job da imagem declara `contents: write` porque `docker-publish.yml` também sabe calcular a versão. Na matriz esse cálculo fica desligado; a permissão precisa existir na chamada.

## `msi-release.yml`

Runner `windows-latest`. Compila o WiX, assina se houver certificado, grava o SHA256 e anexa o MSI ao release.

| Canal | Release |
| --- | --- |
| diário | pre-release, sem marcar como latest |
| final | release normal |

O arquivo publicado é `<produto>-<versão de marketing>.msi`, mais `<arquivo>.msi.sha256` no formato do `sha256sum`. Os dois também sobem como artefato do workflow por 30 dias. O corpo do release ganha um bloco `jma-msi` com o hash e o ProductVersion.

Sem `WINDOWS_CERTIFICATE_BASE64`, a assinatura é pulada e o workflow segue. Com certificado e sem senha, falha. O PFX fica só no passo de assinatura e é apagado no final. O comando de build não vê o certificado.

### Inputs

| Input | Obrigatório | Padrão | Função |
| --- | --- | --- | --- |
| `project` | sim | | Caminho do `.wixproj`, `.sln` ou projeto WiX. Também exposto como `$PROJECT_PATH`. |
| `build-command` | sim | | Bash. Variáveis: `PRODUCT_VERSION`, `MARKETING_VERSION`, `VERSION_TAG`, `VERSION_CHANNEL`, `PROJECT_PATH`. |
| `msi-path` | não | vazio | Arquivo ou glob. Vazio aceita um único `*.msi` fora de `obj/`, ou o único que esteja numa pasta Release. |
| `product-name` | não | nome do repositório | Prefixo do arquivo publicado. |
| `dotnet-version` | não | vazio | SDK passado ao `setup-dotnet`. Vazio usa o SDK do runner. |
| `timestamp-url` | não | `http://timestamp.digicert.com` | Carimbo do tempo do `signtool`. |
| `version` | não | vazio | Versão de marketing já calculada, sem `v`. |
| `channel` | não | vazio | `daily` ou `final` quando `version` vem de fora. |
| `product-version` | não | vazio | ProductVersion. Na final informada por fora, é obrigatório. No diário, se vier vazio, é derivado de `AAAA.M.D.N`. |
| `bump` | não | vazio | Encaminhado ao cálculo interno quando `version` está vazio. |

### Secrets

| Secret | Obrigatório | Função |
| --- | --- | --- |
| `WINDOWS_CERTIFICATE_BASE64` | não | PFX em Base64. |
| `WINDOWS_CERTIFICATE_PASSWORD` | não | Senha do PFX. |

Podem viver no repositório ou na organização. O exemplo repassa os dois; vazios significam “sem assinatura”.

### Outputs

| Output | Conteúdo |
| --- | --- |
| `version` | Versão de marketing sem `v`. |
| `marketing_version` | O mesmo valor. |
| `channel` | `daily` ou `final`. |
| `product_version` | Valor gravado no MSI. |
| `tag` | Tag do release. |
| `msi_name` | Nome do arquivo, por exemplo `TrackOrbit-1.2.0.msi`. |
| `sha256` | Hash em hexadecimal minúsculo. |
| `release_url` | URL do GitHub Release. |

### Repo de MSI

Arquivo pronto: [`examples/msi-desktop.yml`](examples/msi-desktop.yml). O caminho do projeto é ilustrativo: aponte para o `.wixproj` real. No TrackOrbit e na pasta `desktop/` do SaleOrbit a forma é a mesma.

```yaml
name: Publicar MSI

on:
  push:
    branches: [main]
    tags: ["v*.*.*"]
  workflow_dispatch:
    inputs:
      bump:
        description: Incremento da versão final
        required: true
        type: choice
        default: patch
        options: [patch, minor, major]

jobs:
  msi:
    permissions:
      contents: write
    uses: JMAInformatica/.github/.github/workflows/msi-release.yml@v1
    with:
      project: desktop/TrackOrbit.wixproj
      product-name: TrackOrbit
      dotnet-version: 10.0.x
      bump: ${{ inputs.bump }}
      build-command: |
        dotnet build "$PROJECT_PATH" -c Release \
          -p:ProductVersion="$PRODUCT_VERSION" \
          -p:MarketingVersion="$MARKETING_VERSION"
    secrets:
      WINDOWS_CERTIFICATE_BASE64: ${{ secrets.WINDOWS_CERTIFICATE_BASE64 }}
      WINDOWS_CERTIFICATE_PASSWORD: ${{ secrets.WINDOWS_CERTIFICATE_PASSWORD }}
```

SaleOrbit, se publicar imagens e o MSI no mesmo workflow, calcula a versão uma vez:

```yaml
jobs:
  version:
    permissions:
      contents: write
    uses: JMAInformatica/.github/.github/workflows/version.yml@v1
    with:
      bump: ${{ inputs.bump }}

  image:
    needs: version
    permissions:
      contents: write
      packages: write
      id-token: write
    uses: JMAInformatica/.github/.github/workflows/docker-publish.yml@v1
    with:
      dockerfile: Dockerfile
      version: ${{ needs.version.outputs.version }}
      channel: ${{ needs.version.outputs.channel }}

  msi:
    needs: version
    permissions:
      contents: write
    uses: JMAInformatica/.github/.github/workflows/msi-release.yml@v1
    with:
      project: desktop/SaleOrbit.wixproj
      product-name: SaleOrbit
      version: ${{ needs.version.outputs.version }}
      channel: ${{ needs.version.outputs.channel }}
      product-version: ${{ needs.version.outputs.product_version }}
      build-command: |
        dotnet build "$PROJECT_PATH" -c Release \
          -p:ProductVersion="$PRODUCT_VERSION" \
          -p:MarketingVersion="$MARKETING_VERSION"
    secrets:
      WINDOWS_CERTIFICATE_BASE64: ${{ secrets.WINDOWS_CERTIFICATE_BASE64 }}
      WINDOWS_CERTIFICATE_PASSWORD: ${{ secrets.WINDOWS_CERTIFICATE_PASSWORD }}
```

## CI por stack: `ci-dotnet.yml`, `ci-node.yml`, `ci-php.yml`

Cada repo chama o reutilizável da sua stack no `ci.yml` em vez de repetir checkout, SDK, Postgres e scripts. As versões ficam centralizadas aqui: Node `26.14.0` (o mesmo das imagens `node:26.14.0`), Postgres `postgres:18` (o mesmo da produção), .NET `10.0.x` e PHP `8.6`. Quem precisa de outra versão passa o input; mudar o padrão é um PR neste repositório.

Os três rodam por padrão no runner self-hosted (`["self-hosted", "linux", "x64"]`) e não declaram `permissions`: o job chamador declara `contents: read` (e `packages: read` com `nuget-auth`).

### Postgres efêmero

`ci-dotnet.yml` e `ci-node.yml` sobem um Postgres de serviço quando `postgres: true`. O banco `postgres-database` (padrão `ci_test`) já existe quando os passos rodam. O workflow exporta `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`, `PGDATABASE` e `PG_CONTAINER`, e monta as strings de conexão nas variáveis pedidas:

| Input | Formato |
| --- | --- |
| `postgres-env: BYLLOPS_TEST_PG` | `Host=localhost;Port=…;Database=…;Username=…;Password=…` (Npgsql) |
| `postgres-url-env: DATABASE_URL` | `postgresql://usuario:senha@localhost:porta/banco` |

Usuário e senha são literais de CI de um container descartável. Em `env:` os marcadores `${PGHOST}`, `${PGPORT}`, `${PGUSER}`, `${PGPASSWORD}` e `${PGDATABASE}` são trocados pelos valores do serviço.

### `ci-dotnet.yml`

| Input | Padrão | Uso |
| --- | --- | --- |
| `solution` | obrigatório | `.slnx`, `.sln` ou `.csproj` do restore, build e test |
| `dotnet-version` | `10.0.x` | SDK |
| `test` | `true` | `false` só compila |
| `test-args` | vazio | argumentos extras do `dotnet test` |
| `postgres`, `postgres-image`, `postgres-database`, `postgres-env`, `postgres-url-env` | ver acima | Postgres efêmero |
| `nuget-auth` | `false` | exporta `NUGET_GITHUB_TOKEN` para o GitHub Packages |
| `env` | vazio | linhas `KEY=VALUE` |
| `setup-command` | vazio | bash antes do restore |
| `working-directory` | `.` | diretório dos comandos |
| `timeout-minutes` | `30` | limite do job |
| `runs-on` | self-hosted linux x64 | runner em JSON |

```yaml
jobs:
  api:
    permissions:
      contents: read
      packages: read
    uses: JMAInformatica/.github/.github/workflows/ci-dotnet.yml@v1
    with:
      solution: DrReserva.slnx
      nuget-auth: true
      postgres: true
      postgres-env: DRRESERVA_TEST_PG
```

### `ci-node.yml`

Roda `npm ci` e depois `npm run` de cada script de `scripts`, na ordem. Sem `package-lock.json` o `npm ci` falha de propósito.

| Input | Padrão | Uso |
| --- | --- | --- |
| `working-directory` | `.` | diretório do `package.json` |
| `node-version` | `26.14.0` | versão do Node |
| `node-version-file` | vazio | `.nvmrc`, tem precedência |
| `npm-ci-args` | vazio | ex. `--legacy-peer-deps` |
| `scripts` | `lint typecheck test build` | scripts do `package.json` |
| `postgres` e afins | ver acima | Postgres efêmero |
| `postgres-extensions` | vazio | ex. `unaccent pg_trgm ltree` |
| `env` | vazio | linhas `KEY=VALUE` |
| `setup-command` | vazio | bash depois do `npm ci` |
| `post-command` | vazio | bash depois dos scripts |
| `timeout-minutes` | `30` | limite do job |
| `runs-on` | self-hosted linux x64 | runner em JSON |

```yaml
jobs:
  web:
    permissions:
      contents: read
    uses: JMAInformatica/.github/.github/workflows/ci-node.yml@v1
    with:
      scripts: lint typecheck test build
      env: |
        AUTH_SECRET=ci-only-secret-with-at-least-32-characters
```

### `ci-php.yml`

O `setup-php` exige sudo no runner self-hosted, então o PHP roda numa imagem `php:<versão>-cli` montada no job, com o workspace em `/src` e o usuário do runner.

| Input | Padrão | Uso |
| --- | --- | --- |
| `php-version` | `8.6` | tag da imagem oficial |
| `extensions` | vazio | `docker-php-ext-install` |
| `dockerfile` | vazio | linhas extras do Dockerfile (pacotes, `configure`, `ADD` de phar) |
| `lint-paths` | vazio | diretórios verificados com `php -l` |
| `commands` | vazio | bash dentro do container |
| `working-directory` | `.` | diretório dos `commands` |
| `timeout-minutes` | `20` | limite do job |
| `runs-on` | self-hosted linux x64 | runner em JSON (precisa de Docker) |

```yaml
jobs:
  api:
    permissions:
      contents: read
    uses: JMAInformatica/.github/.github/workflows/ci-php.yml@v1
    with:
      extensions: pdo_mysql
      lint-paths: api
      commands: |
        for f in api/*.test.php; do php "$f"; done
```

### CI e publicação sem teste duplicado

Quando o repo publica imagem a cada push na `main`, o `ci.yml` roda em `pull_request` e `workflow_call`, e o `docker-publish.yml` chama `./.github/workflows/ci.yml` antes de versionar. O teste roda uma vez por push, com o mesmo Postgres do PR.

## Segurança: `gitleaks.yml` e `dependency-review.yml`

### `gitleaks.yml`

Varre segredos com gitleaks 8.30.1, baixado da release oficial e conferido por SHA-256. Em `pull_request` olha só os commits do PR; em `push`, os commits novos; no primeiro push de uma branch, em `workflow_dispatch` e em `schedule`, o histórico inteiro. Achados saem com o valor redigido e reprovam o job.

| Input | Padrão | Uso |
| --- | --- | --- |
| `config` | vazio | `.gitleaks.toml` do repo (allowlist de falso positivo) |
| `full-history` | `false` | força varredura do histórico inteiro |
| `timeout-minutes` | `15` | limite do job |
| `runs-on` | self-hosted linux x64 | runner em JSON |

```yaml
jobs:
  gitleaks:
    permissions:
      contents: read
    uses: JMAInformatica/.github/.github/workflows/gitleaks.yml@v1
```

### `dependency-review.yml`

| `mode` | O que faz | Requisito |
| --- | --- | --- |
| `audit` (padrão) | `npm audit` em `npm-directories` e `dotnet list package --vulnerable --include-transitive` em `dotnet-solutions` | nenhum; funciona em qualquer evento |
| `github` | `actions/dependency-review-action` sobre o diff do PR | repo privado precisa de GitHub Advanced Security; fora de PR não faz nada |

| Input | Padrão | Uso |
| --- | --- | --- |
| `fail-on-severity` | `high` | `low`, `moderate`, `high` ou `critical` |
| `npm-directories` | vazio | diretórios com `package-lock.json` |
| `npm-omit-dev` | `false` | ignora devDependencies |
| `dotnet-solutions` | vazio | `.slnx`, `.sln` ou `.csproj` |
| `nuget-auth` | `false` | restore do GitHub Packages |
| `node-version`, `dotnet-version` | `26.14.0`, `10.0.x` | ferramentas |

```yaml
jobs:
  deps:
    permissions:
      contents: read
    uses: JMAInformatica/.github/.github/workflows/dependency-review.yml@v1
    with:
      npm-directories: clients/byllops-client-js
      dotnet-solutions: ByllOps.slnx
```

Uma vulnerabilidade nova publicada hoje reprova o CI de amanhã sem mudança no código. Por isso o modo `audit` fica melhor num job separado do CI obrigatório, ou agendado.

## Padrão de `.env`

Cada projeto versiona um `.env.example` com todas as variáveis que o processo lê. O `.env` real fica no `.gitignore` e no `.dockerignore`. O compose aponta `env_file` para o `.env`. Segredo não entra na imagem e não entra em `build-args`.

`.gitignore` e `.dockerignore`:

```gitignore
.env
.env.*
!.env.example
```

```yaml
services:
  api:
    image: ghcr.io/jmainformatica/exemplo:edge
    env_file:
      - .env
```

Modelos em [`examples/env/`](examples/env/).

## O que roda neste repositório

`.github/workflows/lint.yml` executa actionlint 1.7.12 (com checksum), shellcheck e `tests/version_test.sh` (tags, ProductVersion, reexecução e dois builds paralelos no mesmo dia). `.github/workflows/selftest-ci.yml` chama `ci-dotnet.yml`, `ci-node.yml` (com e sem Postgres) e `ci-php.yml` contra as fixtures de `tests/fixtures/` no runner self-hosted. Os YAML de `examples/` são modelos para colar nos outros repositórios: não disparam daqui, mas o actionlint confere a sintaxe.
