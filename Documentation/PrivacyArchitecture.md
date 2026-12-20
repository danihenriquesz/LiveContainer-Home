# Privacidade por contentor · etapas 1 a 5

A referência desta alteração é o LiveContainer Home 1.1.2, revisão
`b720869ae9c8f41422ce717b08591fcce0399e93`. O ponto de revisão termina na
separação do armazenamento. O editor gráfico de perfis, os novos controlos de
identidade e a política de rede ficam para etapas posteriores.

## Arranque

A aplicação principal e as janelas de LiveProcess preparam o contentor em
`LCBootstrap.m`. O gestor associa o diretório físico a uma reserva e a um perfil.
A identidade do diretório inclui o volume, o inode e a data de criação. Uma cópia
ou uma transferência que recrie a pasta pode receber uma reserva nova. O número
guardado num `LCContainerInfo.plist` importado não autoriza a reutilização do grupo.

O processo da extensão recebe a configuração do processo principal. O gestor
confirma a reserva antes de inicializar a mesma política de armazenamento nos
dois percursos. As extensões têm diretórios próprios e usam a política de
App Groups do contentor principal. O SideStore integrado conserva o seu percurso.

## Perfis e módulos

O gestor comum fica em `LiveContainer/Tweaks/Privacy/`, no alvo
`LiveContainerShared`. O Swift acede às mesmas operações que o arranque Objective-C
através do cabeçalho de integração existente. Isto evita duas implementações
da leitura do perfil.

O diretório de gestão é `LiveContainer/Privacy` no App Group do anfitrião,
com recurso a `Library/Application Support/LiveContainer/Privacy` na ausência
de App Group. O índice `KeychainRegistry.plist` relaciona o diretório, os UUID,
a reserva e os processos. Cada perfil é um plist binário em
`Profiles/<UUID>.plist`. A versão 1 contém os campos de identidade do perfil e
do contentor, nome, revisão, datas, estado, módulos e as secções de configuração.
As secções de funcionalidades futuras estão vazias. O gestor preserva chaves
originais do contentor e grava uma cópia da revisão anterior nas edições.

Uma alteração exige a revisão lida pelo editor. A gravação é atómica por ficheiro
e inclui releitura. Os vários ficheiros e a Keychain não formam uma única
transação. Um erro de armazenamento pode impedir o arranque até à recuperação
da configuração. Não substituir o índice manualmente.

`LCPrivacyModule` é o contrato para módulos opcionais integrados na compilação
do fork. O registo fecha quando o processo ativa o primeiro contexto. Cada
identificador tem uma opção independente em `modules`. O prefixo `lc.` está
reservado. Um módulo ausente, indisponível, que devolva um erro ou lance uma
exceção Objective-C recebe um estado próprio. O registo continua com os
restantes. Um módulo nativo faz parte do processo e pode causar falhas fatais
ou bloqueios. O perfil contém apenas dados.

Os controlos de armazenamento obrigatórios são aplicados antes dos módulos
opcionais. Desativar a Keychain bloqueia os pedidos abrangidos. Falhas de
atribuição ou validação de grupo interrompem o arranque. Os novos contentores
usam App Groups isolados por omissão. A escolha explícita de partilha da versão
anterior é mantida. A partilha permite ver dados comuns por definição.

## Migração e reposição

O grupo 0 contém as reservas. Podem ser atribuídos até 127 grupos de dados,
dependendo da assinatura, dos itens antigos e dos grupos já utilizados.
Os itens da versão anterior não têm prova suficiente de propriedade exclusiva.
Os grupos ocupados são conservados e ignorados. Na primeira abertura pode ser
necessário voltar a iniciar sessão. Não usar credenciais de produção nos ensaios.
Uma reposição exige a reserva correta e a ausência de processos ativos. As
operações de eliminação são verificadas por classe. Um erro a meio da reposição
pode deixar uma eliminação parcial. O grupo permanece reservado se a limpeza
não puder ser confirmada.

## Limites

O isolamento aplica-se aos caminhos geridos e às chamadas abrangidas pelo
LiveContainer. O mecanismo de interposição não confirma a cobertura de todas
as chamadas. Estes controlos não dão a cada convidado uma sandbox independente
do iOS. O acesso direto a recursos do processo, o comportamento do WebKit e
o funcionamento em dispositivos assinados precisam de testes próprios.

Os perfis não emulam App Attest nem DeviceCheck e não fornecem atestações.
App Attest utiliza uma chave protegida por hardware e certificada pela Apple.
DeviceCheck exige um token do dispositivo e serviços da Apple. A opção original
de dyld permanece inalterada. A alteração não inclui ocultação de jailbreak,
instrumentação ou alteração de entitlements.

Ver [ensaios em dispositivo](../HomeTests/Privacy/DEVICE.md).
