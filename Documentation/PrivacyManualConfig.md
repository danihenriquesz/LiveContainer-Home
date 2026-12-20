# Testar os perfis por contentor sem o editor gráfico

## Criar e selecionar no iPhone

Nesta fase existe **um perfil de privacidade por contentor**. O gestor cria o perfil
e reserva o grupo da Keychain ao preparar o primeiro lançamento. A seleção do
contentor determina o perfil. Ainda não há uma lista de perfis alternativos
dentro do mesmo contentor. O seletor de modelos da Home 1.1.2 pertence à
instalação da app e é independente deste perfil.

1. Usa uma app de teste e dados descartáveis. Mantém premido o ícone e abre
   **Definições → Contentor**. Os nomes podem surgir em inglês.
2. Escolhe **New Data Folder** e dá o nome **Teste A** à pasta. Cria **Teste B**
   da mesma forma. Também podes usar o contentor que a primeira abertura da
   app criou automaticamente.
3. No ecrã inicial, mantém premido o ícone. Com mais de um contentor, a opção
   **Contentor** permite selecionar **Teste A**. Na lista de apps, os nomes podem
   aparecer diretamente no menu. A marca de seleção indica o contentor escolhido.
4. Abre a app uma vez e fecha todas as janelas dessa app. Seleciona **Teste B**
   e abre-a. Cada contentor deve ficar com o seu próprio perfil.
5. Para tornar a escolha persistente, abre as definições do contentor e escolhe
   **Set As Default Container**. Para testar o isolamento de grupos de ficheiros,
   mantém **Isolate App Group** ligado nos dois contentores. Essa opção existente
   permite guardar a definição sem editar ficheiros.

O processo em execução conserva a configuração com que arrancou. Fecha também
as extensões da app antes de repetir o ensaio. Se a reserva da Keychain falhar,
o arranque pode ser recusado. Não atribuas um grupo à mão.

## Localizar o ficheiro certo

Nas definições do contentor, consulta **Container Folder Name**. O nome da
pasta pode ser diferente do nome que escolheste. Na raiz dos dados do contentor,
lê `LCContainerInfo.plist` para obter `privacyProfileID` e `privacyContainerID`.
O primeiro é o nome do ficheiro de perfil sem a extensão. O segundo identifica
o proprietário. Os dois devem coincidir com os valores internos do perfil.

| Local | Caminho relativo à raiz indicada |
|---|---|
| Dados privados do LiveContainer | `Documents/Data/Application/<pasta>/LCContainerInfo.plist` |
| Contentor partilhado no App Group do anfitrião | `LiveContainer/Data/Application/<pasta>/LCContainerInfo.plist` |
| Contentor externo | `LCContainerInfo.plist` na pasta externa autorizada |
| Perfil, se o anfitrião tiver App Group | `LiveContainer/Privacy/Profiles/<privacyProfileID>.plist` dentro desse App Group |
| Perfil, se o anfitrião não tiver App Group | `Library/Application Support/LiveContainer/Privacy/Profiles/<privacyProfileID>.plist` na pasta de dados do anfitrião |

**Abrir pasta de dados** dá acesso à pasta do convidado quando disponível.
O perfil fica na área de gestão do anfitrião, que pode não estar acessível na
app Ficheiros. A edição direta requer acesso autorizado ao ficheiro dessa
instalação de teste. Se só tiveres acesso à pasta do convidado, podes criar
e alternar contentores e usar a opção de App Groups. Não consegues editar o
perfil completo através dessa pasta.

O ficheiro `KeychainRegistry.plist`, um nível acima de `Profiles`, contém
as associações geridas pelo anfitrião. Não edites esse índice, `Profile.lock`,
`keychainGroupId`, os UUID ou os ficheiros `.previous`. Alterar o UUID na ficha
do convidado ou copiar o perfil de A para B não seleciona um novo perfil.

## Formato exato da versão 1

O ficheiro gravado pelo gestor é uma property list binária da Apple
(`bplist00`), com um dicionário na raiz. O exemplo em XML representa os mesmos
tipos para leitura. Os UUID e as datas são fictícios. **Edita o ficheiro
gerado pela app, preservando a identidade desse contentor.**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>schemaVersion</key><integer>1</integer>
    <key>revision</key><integer>1</integer>
    <key>profileID</key><string>86FD4873-B305-4DF7-8573-43A1D13CB24A</string>
    <key>containerID</key><string>74455375-EC3A-4385-A275-406517402224</string>
    <key>displayName</key><string>Default</string>
    <key>enabled</key><true/>
    <key>createdAt</key><date>2026-12-20T00:00:00Z</date>
    <key>updatedAt</key><date>2026-12-20T00:00:00Z</date>
    <key>identity</key><dict/>
    <key>regionalSettings</key><dict/>
    <key>deviceTestProfile</key><dict/>
    <key>network</key><dict/>
    <key>keychain</key>
    <dict>
        <key>policy</key><string>exclusive</string>
    </dict>
    <key>filesystem</key>
    <dict>
        <key>isolateAppGroup</key><true/>
    </dict>
    <key>modules</key>
    <dict>
        <key>lc.appGroups</key><true/>
        <key>lc.keychain</key><true/>
    </dict>
</dict>
</plist>
```

| Campo ou grupo de campos | Tipo e comportamento |
|---|---|
| `schemaVersion`, `revision` | Inteiros. Versão 1 e revisão positiva, inicialmente 1. |
| `profileID`, `containerID` | Strings UUID canónicas em maiúsculas, atribuídas pelo gestor. |
| `displayName` | String. A etiqueta interna do perfil é independente do nome do contentor. |
| `createdAt`, `updatedAt` | Datas plist em UTC. Preserva a data de criação. |
| `enabled` | Booleano. Controla os módulos opcionais. As proteções obrigatórias de armazenamento mantêm-se. |
| `modules` → `lc.appGroups` | Booleano obrigatório. Ligado usa o diretório do contentor. Desligado permite partilha entre convidados para o mesmo identificador de grupo. |
| `modules` → `lc.keychain` | Booleano obrigatório. Ligado restringe as operações abrangidas ao grupo reservado. Desligado recusa essas operações. Não apaga itens nem liberta a reserva. |
| `filesystem` → `isolateAppGroup` | Booleano que acompanha `lc.appGroups`. Usa a opção existente na app para atualizar ambas as representações e os metadados. O arranque consulta `modules`. |
| `keychain` → `policy` | String `exclusive`. A atribuição é feita pelo gestor, não há um número de grupo configurável neste campo. |
| `identity`, `regionalSettings`, `deviceTestProfile`, `network` | Dicionários obrigatórios, vazios nesta fase. Preenchê-los não ativa novos controlos. |

As chaves `lc.appGroups` e `lc.keychain` incluem o ponto literalmente. São
chaves do dicionário `modules`, não caminhos dentro de um dicionário `lc`.
Usa booleanos plist reais. O nome de um módulo desconhecido é ignorado e não
carrega código. Os ficheiros não podem exceder 1 MiB.

## Teste manual reversível da Keychain

Usa apenas uma app de teste que registe o resultado de uma leitura ou escrita
com dados fictícios. Não uses uma conta real. O bloqueio de acesso pode fazer
uma app interpretar o resultado como uma sessão terminada.

1. Verifica primeiro que A e B funcionam com as definições iniciais. Fecha
   a app, as extensões e o LiveContainer em todas as instâncias.
2. Guarda uma cópia intacta do ficheiro de A fora da pasta de gestão.
   Confirma os UUID. Trabalha numa segunda cópia local com um editor de plist
   que preserve os tipos. Em alternativa, usa o exemplo Python abaixo.
3. Em `modules`, altera apenas o booleano `lc.keychain` para falso. Aumenta
   `revision` em 1 e atualiza `updatedAt` como data UTC. Mantém as outras chaves.
4. Grava em formato binário e relê a cópia. Se a revisão original ou os UUID
   já tiverem mudado no dispositivo, interrompe a substituição e volta a ler.
   Substitui apenas o ficheiro de A, com o mesmo nome e as mesmas permissões.
   A edição externa não passa pelo bloqueio nem pela cópia automática do gestor.
5. Reabre A. Espera-se que os pedidos `SecItem` abrangidos sejam recusados
   com `errSecMissingEntitlement`. B deve manter o acesso aos seus dados.
6. Fecha os processos outra vez. Repete com o valor verdadeiro e uma nova
   revisão. A deve voltar a ler o marcador inicial. Se a estrutura for inválida
   e o arranque falhar, repõe a cópia intacta do mesmo contentor.

Este exemplo usa Python 3 numa **cópia local** com o nome original
`<privacyProfileID>.plist`. A saída é uma nova cópia em `editado/`. Guarda o
código como `editar_perfil.py` e executa
`python3 editar_perfil.py <ficheiro.plist> <privacyContainerID> bloquear`.
Substitui os campos entre ângulos pelos valores reais. Para reativar, usa
`permitir` sobre uma cópia atualizada num novo diretório de trabalho.

```python
import datetime
import pathlib
import plistlib
import sys
import uuid

_, ficheiro, dono, acao = sys.argv
origem = pathlib.Path(ficheiro)
perfil = plistlib.loads(origem.read_bytes())
if (acao not in {"bloquear", "permitir"}
        or perfil["schemaVersion"] != 1
        or perfil["containerID"] != str(uuid.UUID(dono)).upper()
        or perfil["profileID"] != origem.stem
        or type(perfil["revision"]) is not int or perfil["revision"] < 1
        or type(perfil["modules"]["lc.keychain"]) is not bool):
    raise SystemExit("Confirma o ficheiro, o proprietário e a ação.")
perfil["modules"]["lc.keychain"] = acao == "permitir"
perfil["revision"] += 1
agora = datetime.datetime.now(datetime.timezone.utc)
perfil["updatedAt"] = agora.replace(tzinfo=None, microsecond=0)
dados = plistlib.dumps(perfil, fmt=plistlib.FMT_BINARY, sort_keys=False)
if len(dados) > 1024 * 1024 or plistlib.loads(dados) != perfil:
    raise SystemExit("Não foi possível validar a cópia.")
destino = origem.parent / "editado" / origem.name
destino.parent.mkdir(exist_ok=True)
with destino.open("xb") as saida:
    saida.write(dados)
print(destino)
```

Os resultados indicados são critérios de aceitação. A execução num iPhone
continua pendente. Consulta a [lista de ensaios em dispositivo](../HomeTests/Privacy/DEVICE.md).
