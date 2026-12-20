# LiveContainer Home · relatório da Fase 1

**Etapas 1 a 5 em revisão. Validação num iPhone físico pendente.** A fase
termina no isolamento do armazenamento. As etapas 6 a 12 ficam paradas até
à validação no dispositivo. A prioridade seguinte indicada é o editor gráfico
de perfis da etapa 8.

| Referência | Revisão |
|---|---|
| Home 1.1.2 | [b720869](https://github.com/danihenriquesz/LiveContainer-Home/commit/b720869ae9c8f41422ce717b08591fcce0399e93) |
| Código verificado | [429f14c](https://github.com/danihenriquesz/LiveContainer-Home/commit/429f14cde54a76605f8003e7af4cb9c8b939651c) |
| Execução em macOS | [Testes e compilação no GitHub Actions](https://github.com/danihenriquesz/LiveContainer-Home/actions/runs/50561654944) |
| Alterações para revisão | [Diff da 1.1.2 até à branch de privacidade](https://github.com/danihenriquesz/LiveContainer-Home/compare/b720869ae9c8f41422ce717b08591fcce0399e93...feature/container-privacy) |

A branch `feature/container-privacy` já contém a alteração. Para a rever
noutra cópia limpa da 1.1.2, guarda o patch ao lado da pasta do repositório
e executa a partir da raiz dessa cópia.

```bash
git apply --check ../LiveContainer-Home-Fase1.patch
git apply ../LiveContainer-Home-Fase1.patch
```

## Compilação iOS

O Xcode 26.3 (17C529) com o SDK iOS 26.2 concluiu `CLEAN SUCCEEDED` e
`BUILD SUCCEEDED` para a Fase 1 em `Release`, com destino
`generic/platform=iOS` e uma pasta DerivedData nova. Os seis binários
verificados contêm a arquitetura arm64.

O erro de parâmetros foi corrigido ao deixar o destino genérico do iOS
selecionar a arquitetura. Retirou-se `-arch arm64` da chamada a
`xcodebuild`. A verificação posterior usa `lipo` com o caminho do ficheiro
antes de `-verify_arch arm64`. A verificação inclui o executável da app,
os frameworks LiveContainerShared e LiveContainerSwiftUI e as extensões
LiveProcess, LaunchAppExtension e ShareExtension.

A 1.1.2 também passou a compilação e as seis verificações no mesmo Mac.
**Zero erros nas duas compilações.** Permanecem avisos. O script registou
162 linhas de aviso distintas na Fase 1 e 168 na 1.1.2, após `sort -u` em
cada log de compilação. Esta contagem inclui linhas de contexto. Todas as
linhas da Fase 1 tinham correspondência na referência depois de remover
caminhos de trabalho, posições no código, horas e identificadores de processo.
Entre os avisos herdados estão a versão da extensão diferente da versão da app
(`CFBundleVersion`), a regra de ativação `TRUEPREDICATE` e `UILaunchImages`
obsoleto. A compilação de teste não valida a distribuição.

A compilação usou `CODE_SIGNING_ALLOWED=NO`. Não foi assinado, exportado
ou instalado um IPA. Verificar os binários não exercita o arranque da app,
a autorização de grupos da Keychain ou a execução de extensões no iOS.

### Reproduzir no Mac

Com o Xcode selecionado, executa estes comandos na raiz da branch de revisão
com o histórico da 1.1.2 disponível. O último comando usa uma pasta de
compilação temporária e elimina-a no fim.

```bash
git submodule update --init --recursive
python3 HomeTests/Privacy/regression.py --baseline
bash HomeTests/run.sh
bash HomeBuild/privacy-check.sh
```

O [workflow](../.github/workflows/container-privacy.yml) também executa a
suite original a partir de uma cópia separada da 1.1.2. O script de compilação
aceita a raiz dessa cópia como argumento para comparar as duas versões.

## Resultados dos testes

A suite original passou nas duas versões. Inclui 3388 disposições de páginas,
os 27 modelos preexistentes da Home, 48 textos em três idiomas e verificações
com pacotes sintéticos. Os modelos da Home são independentes dos novos perfis
de privacidade.

| Regressão | Código da 1.1.2 | Código da Fase 1 | Ensaio complementar em macOS |
|---|---|---|---|
| Pedido rejeitado pela Keychain | Nova tentativa com os parâmetros originais | Cada operação abrangida chama a implementação original no máximo uma vez | Sete operações com grupo restrito, erro original e ausência de segunda tentativa |
| Grupos atribuídos por app | Escolha local sem exclusividade global | Reserva gerida pelo anfitrião e verificação de proprietário | 127 posições possíveis, exclusão da posição de controlo, grupos ocupados ou indisponíveis, esgotamento e reposição de A sem apagar B |
| Inicialização da extensão | Percurso diferente da app | A app e a extensão chamam `LCPrivacyStart` antes de carregar a app convidada | O gestor aceita a configuração correspondente e rejeita outro contentor ou uma reserva diferente |

A comparação com a 1.1.2 é uma [análise do código](../HomeTests/Privacy/regression.py).
**Os ensaios de Keychain usam operações simuladas em memória.** O
[teste Objective-C](../HomeTests/Privacy/runtime.m) exercita o gestor, o registo
e as sete funções de tratamento de pedidos com substitutos das chamadas de
Security. A verificação da extensão usa o mesmo processo de teste. Estes
ensaios não iniciam uma extensão real.

Outros testes cobrem o plist binário, conflitos de revisão, metadados
copiados, migração, configuração corrompida e registo de módulos opcionais
externos, ausentes ou com erro. O [teste em C](../HomeTests/Privacy/policy.c)
usa diretórios temporários, ligações simbólicas e dois processos para verificar
a separação de caminhos e a exclusão de escritas concorrentes.

## O que falta validar no iPhone

Usar uma instalação de teste assinada, dados descartáveis e uma app de teste
com extensão. Registar o modelo, versão do iOS, revisão, modo de execução e
resultado de cada cenário. A [lista de ensaios](../HomeTests/Privacy/DEVICE.md)
detalha os critérios de aceitação.

- [ ] **Hooks em execução.** Confirmar a ativação efetiva de litehook e do
  runtime Objective-C no processo principal, em LiveProcess e nas extensões,
  com e sem TweakLoader. A verificação inicial não comprova a cobertura.
- [ ] **Keychain real.** Exercitar leitura, criação, alteração, eliminação e
  chaves com grupos autorizados pelo iOS. Testar dois contentores por instalação,
  operações rejeitadas, concorrência, reinício, reposição e assinatura sem
  grupos suficientes.
- [ ] **Propagação às extensões.** Gravar na app e ler na extensão, inverter
  os papéis e repetir no outro contentor. Confirmar a mesma revisão, o grupo
  reservado, o diretório de App Groups e a rejeição de configurações divergentes.
- [ ] **Ficheiros e atualização.** Verificar documentos, preferências, pasta
  temporária, cookies do WebKit e App Groups em multitarefa, após migração
  da 1.1.2 e com armazenamento externo indisponível. Testar a Home e o SideStore.
- [ ] **Perfis.** Alternar A e B e confirmar que uma alteração só entra em
  vigor no lançamento seguinte. Testar a recusa de reposição com processos
  ativos.

## Utilização e limites

Segue o [guia de configuração manual](PrivacyManualConfig.md) para criar ou
selecionar contentores e editar uma cópia do plist. Cada contentor tem um único
perfil automático. Editar o plist completo exige acesso à área de gestão da
instalação. Usa uma cópia dos dados da 1.1.2. Os grupos antigos ocupados são
preservados e a mudança de grupo pode exigir um novo início de sessão.

A [arquitetura](PrivacyArchitecture.md) descreve os caminhos geridos e os
limites do isolamento dentro de um processo partilhado. App Attest e DeviceCheck
não são emulados. A opção existente de dyld mantém-se intacta. A Fase 1 exclui
a ocultação de jailbreak ou instrumentação e a falsificação de entitlements.
