# LiveContainer Home

Uma versão independente do [LiveContainer](https://github.com/LiveContainer/LiveContainer) com um ecrã inicial para iPhone e iPad. Baseada na versão 3.8.15, revisão [5c4900e](https://github.com/LiveContainer/LiveContainer/commit/5c4900e1f20d802c043646f55c93c66dcd131db0). Alterações de 17 a 26 de dezembro de 2026 distribuídas com a [licença AGPL-3.0](LICENSE).

## Widgets

Mantém o dedo num espaço vazio e toca em **Editar → Adicionar widget**. Em alternativa, usa **… → Adicionar widget** na última página. Escolhe **Relógio** ou **Calendário** na galeria, desliza entre os modelos e tamanhos e toca em **Adicionar widget**. Também podes arrastar uma pré-visualização diretamente para a grelha.

O relógio tem duas versões analógicas, uma digital e uma mundial com Lisboa, Nova Iorque, Tóquio e Sydney. O calendário mostra o mês ou o dia sem ler os teus eventos. Os modelos são locais e funcionam sem ligação à Internet. A galeria não carrega extensões de outras apps do iPhone.

Toca no widget para mudar de modelo. Mantém o dedo sobre ele para ver as opções. Em edição, arrasta o widget para mudar de lugar ou usa o canto inferior direito para redimensionar. Arrasta para a esquerda para o tornar pequeno, para a direita para o alargar ou para baixo para o tornar grande. A grelha ajusta o espaço à janela e guarda as alterações quando largas o dedo. Para remover o widget, toca em **−** e confirma.

## Barra de pesquisa e estilos

Toca em **Pesquisar** ou desliza para baixo sobre a grelha. As sugestões dão prioridade às apps usadas recentemente. Toca em **Mostrar mais** para ver as restantes. A pesquisa é local e ao fechar voltas à mesma página, mesmo que o teclado tenha mudado de tamanho.

Ao escrever, um nome exato tem prioridade sobre uma correspondência parcial. Toca na sugestão para completar o texto ou confirma no teclado para abrir o melhor resultado com o método habitual de autenticação. Para fechar a pesquisa, toca na lupa ou na área vazia. A lista completa e a instalação de um IPA, quando disponível, também têm atalhos na pesquisa.

Ao deslizar entre páginas, a lupa e o texto dão lugar aos pontos. A página atual fica realçada. Após uma pausa, a pesquisa volta a aparecer. Também podes arrastar a barra para a direita ou para a esquerda para percorrer várias páginas com um só gesto. Ao soltar, ficas na página escolhida. Com uma única página, a pesquisa continua disponível.

Em **Personalizar → Estilo do ecrã principal**, escolhe **iOS 18** (predefinido) ou **iOS 26/27**. A pré-visualização acompanha o estilo e o fundo escolhidos. No estilo 26/27, a Dock e a barra usam o fundo escolhido para simular vidro. A partir do iOS 17, uma passagem Metal curva os detalhes da fotografia junto aos bordos e mantém o centro nítido. A barra e a Dock não voltam a desfocar a imagem já processada. As pastas usam Liquid Glass nos sistemas compatíveis. Em iOS 15 e 16 o efeito é mais simples. A barra respeita Reduzir movimento e Reduzir transparência. Com VoiceOver, usa os gestos de ajuste para mudar de página e o duplo toque para pesquisar.

Em **Personalizar**, toca em qualquer ponto da miniatura de um fundo para o selecionar. Podes alternar entre as quatro cores e a fotografia guardada. A fotografia continua disponível até a substituíres ou removeres. Ao regressares à app, o Launcher mantém a fotografia selecionada. Se o processo reiniciar ou se o iOS precisar de libertar memória, o Launcher apresenta uma pré-visualização da mesma fotografia enquanto prepara a imagem completa. As fotografias guardadas nas versões anteriores continuam a funcionar.

## ProMotion

A partir do iOS 18, o LiveContainer pede ao sistema até 120 Hz durante as atualizações das janelas visíveis e ativas em ecrãs compatíveis. O pedido também se aplica à execução direta e às janelas de multitarefa. É suspenso em segundo plano, em modo de baixo consumo ou quando o dispositivo aquece demasiado. Durante um deslize entre páginas, um gesto na barra ou o arrasto de um ícone, a janela do launcher pede a frequência máxima disponível até 120 Hz. O pedido contínuo termina 0,6 segundos após o último sinal de movimento. A mudança de página mantém a lista de apps e o fundo em memória.

Ao largares o dedo na grelha, uma animação do Core Animation desloca as páginas até ao destino e pede diretamente a frequência máxima disponível, até 120 Hz. A velocidade inicial depende do gesto. Na Home 1.3.4, a grelha avança mais depressa a meio do percurso e trava suavemente ao chegar à página seguinte. A duração é calculada em segundos, independentemente da frequência do ecrã. Um novo deslize pode interromper a animação na posição visível. A pesquisa, as grelhas com deslocação vertical, o VoiceOver e a opção Reduzir movimento mantêm a paginação do sistema.

O iOS decide a frequência efetiva. Uma app que produz 30 ou 60 imagens por segundo pode continuar a fazê-lo. O LiveContainer deixa intactos os ficheiros e os limites de renderização de cada app. Para medir a fluidez, compara a mesma deslocação numa app, em execução direta e em multitarefa, num iPhone ProMotion com o Instruments. O simulador permite verificar o aspeto e os gestos, mas não mede a frequência do painel.

## Nome e ícone

Mantém premida uma app e escolhe **Nome e ícone**. Escreve um nome ou escolhe uma fotografia ou um ficheiro de imagem. A pré-visualização mostra o recorte quadrado ao centro. Toca em **Guardar**. Para repor só o nome, limpa o campo com o **×**. Para repor só a imagem, usa **Repor ícone original**. **Cancelar** descarta a edição.

A grelha, as pastas, a Dock e a lista completa mostram as escolhas. A pesquisa reconhece o nome original, o novo e o identificador. As cópias da mesma app podem ter aparências diferentes. Os contentores da mesma cópia partilham a escolha. A aparência fica nesta instância do LiveContainer e acompanha as atualizações que substituem a mesma instalação. Desinstalar essa cópia pelo menu remove a personalização. O nome original continua visível nas operações de sistema, nos atalhos exportados e nas confirmações de remoção.

Apenas o LiveContainer guarda estas preferências. O índice e as imagens reduzidas, até 384 × 384, ficam em `Library/Application Support/LCHomeAppearance.v1` no espaço privado do anfitrião. O editor não altera ficheiros da app, dados dos contentores, assinaturas ou identificadores. As miniaturas originais usadas também pela extensão de partilha ficam em `.LCOriginalIcons`, ao lado de `Applications`. As imagens antigas dentro das apps ficam intactas.

### O próprio LiveContainer

Abre **Personalizar → LiveContainer no ecrã principal** ou procura a mesma opção nas **Definições**. Escolhe **Predefinido**, **Azul clássico** ou **Grafite**. O iOS confirma a alteração do ícone. A lista depende dos ícones disponíveis na instalação. O nome do pacote instalado mantém-se. Para teres um nome e uma imagem à tua escolha no ecrã principal, toca em **Criar na app Atalhos**, adiciona **Abrir app**, escolhe LiveContainer e, nos detalhes, usa **Ecrã principal**. Personaliza o nome e a imagem do atalho e toca em **Adicionar**.

## Editar o ecrã principal

Mantém o dedo numa zona vazia durante cerca de meio segundo. Os ícones começam a oscilar e a pesquisa dá lugar aos pontos das páginas. Para terminar, toca em **Concluído** ou numa zona vazia da grelha. A opção **Reduzir movimento** mantém os controlos de edição sem a oscilação.

Na grelha, **−** pede confirmação para desinstalar uma app local. As pastas não têm **−**. Para desagrupar as apps, abre o menu da pasta fora do modo de edição e confirma a escolha. Dentro de uma pasta, **−** devolve a app à grelha. Na Dock, **−** apenas desafixa o ícone. Os atalhos fixos e as apps partilhadas na grelha não têm botão de desinstalação.

## Começar

1. Os ícones **+ Adicionar app** e **… Mais opções** ficam no fim da última página, depois das apps e das pastas. Toca em **+** para escolher um ficheiro IPA, usar uma ligação ou abrir **Fontes**. A instância secundária mantém apenas **…**.
2. Toca no ícone de uma app para a abrir. Desliza para mudar de página. Toca na barra acima da Dock para pesquisar. Ao cancelar a pesquisa regressas à página anterior.
3. Mantém o dedo sobre o ícone e levanta-o sem arrastar para abrir o menu de contentores, multitarefa, definições e remoção.
4. Para criar uma pasta, mantém premida uma app e arrasta-a até ao centro de outra. Larga quando o ícone de destino aumentar de tamanho. Larga no centro de uma pasta para adicionar a app.
5. Para mover uma app ou uma pasta inteira, arrasta-a para a margem de outro ícone. Os outros ícones afastam-se para abrir espaço enquanto arrastas. A ordem é guardada quando largas o dedo. Uma pasta também pode ocupar o lugar de outro ícone. Mantém o dedo junto à margem do ecrã para mudar de página.
6. Toca na pasta para a abrir. Mantém o dedo no título durante cerca de meio segundo para entrar em edição sem abrir o teclado. Quando os ícones estiverem a oscilar, toca no título para escrever. O **×** limpa o texto. Confirma no teclado ou toca no fundo desfocado para terminar a edição do nome. Um nome vazio mantém o título anterior. Toca no fundo com o teclado fechado para sair da pasta.
7. Arrasta uma app para fora da pasta e espera um instante sem levantar o dedo para escolher o destino. Também podes escolher **Retirar da pasta** no menu da app ou tocar em **−** no modo de edição. Uma pasta guardada conserva o nome e a posição mesmo com uma só app. Se criares a pasta ou lhe adicionares apps e voltares a deixar só uma durante a mesma edição, a app ocupa o lugar da pasta. Uma pasta vazia desaparece sempre. Os contentores e os dados ficam onde estavam.
8. Mantém uma pasta premida sem arrastar para a renomear, fixar na Dock ou desagrupar. Em **… → Personalizar**, escolhe um fundo, ajusta a luminosidade ou muda o tamanho dos ícones. Alterar a ordenação em **… → Organizar apps** substitui a ordem manual da grelha.

Para mover várias apps, começa a arrastar uma e toca noutras da mesma grelha ou da mesma pasta com um segundo dedo. O número azul conta as apps selecionadas. Larga na grelha ou sobre outra app ou pasta. Na Dock, move um ícone de cada vez.

A Dock aceita até quatro ícones de apps ou pastas e mantém os nomes acessíveis ao VoiceOver. Os menus **+** e **…** acompanham o fim da grelha quando instalas ou moves apps. Não podem ser arrastados, fixados ou incluídos em pastas. A pesquisa mostra as apps individualmente, incluindo as que estão em pastas. Volta à grelha para as arrastar. Os atalhos que dão lugar às apps continuam disponíveis em **…**. A pesquisa também encontra as apps da Dock. As apps ocultas continuam na **Lista completa de apps**, com a autenticação e os gestos originais. Toca na casa na barra superior para regressar ao ecrã inicial.

O modo completo mantém os separadores e as opções avançadas. Em iOS 15, a barra de separadores também fica visível no ecrã inicial. A multitarefa requer iOS ou iPadOS 16 ou posterior e as extensões da app. Se a multitarefa estiver definida como modo de abertura padrão, o menu de pressão longa mostra a opção de abertura normal.

## Retomar apps

Quando abres uma janela virtual a partir de um ícone, a janela cresce a partir desse ponto. Ao fechar, regressa ao ícone se ele continuar visível. No arranque normal, o Launcher dá resposta visual ao toque enquanto prepara a app. O iOS controla a passagem para o novo processo, incluindo os pedidos de autenticação. A duração dessa passagem pode variar.

Na Home 1.2.0, quando o iOS volta a ligar uma janela, o Launcher recupera a sessão que ainda está em execução. A desvinculação temporária de uma janela já não pede o fecho da app. No modo normal, a app ocupa o próprio processo do LiveContainer. O iOS pode terminar processos em segundo plano por falta de memória. Nesses casos, o conteúdo recuperável depende da app. A atualização não ativa o reinício automático nem altera a opção que já escolheste.

## Funcionalidades da Home 1.1.2

Esta versão mantém a navegação da 1.1.1 e oferece 27 perfis de modelo para testes locais em apps de 64 bits.

1. Mantém o ícone premido e abre as definições da app. Em **Modelo simulado**, escolhe uma família e um modelo. As duas variantes do iPhone 18 Pro Max estão identificadas pelos códigos `iPhone19,7` e `iPhone19,3`. A escolha da versão anterior mantém-se.
2. Toca em **Verificar perfil local**. O LiveContainer lê a preferência guardada e testa a conversão do código do modelo localmente. Este teste funciona sem abrir a app e sem enviar dados. A informação apresentada por cada app ou serviço pode ser diferente.
3. Se a app já estiver aberta, fecha todas as janelas dessa app e volta a abri-la. A alteração aplica-se a todos os contentores da mesma instalação. Para desativar a simulação, escolhe **Dispositivo real**.

Uma preferência inválida pode ser reposta individualmente. Se outra instância já tiver mudado o modelo, o seletor mostra a escolha mais recente antes de permitir que a substituas.

### Outras opções do ecrã inicial

- **Dock**. Desativa **Mostrar Dock** em **… → Personalizar**. As apps fixadas aparecem na grelha e regressam à mesma posição quando reativas a Dock. A barra de janelas da multitarefa continua independente.
- **Multitarefa**. Duas janelas no canto superior direito do ícone indicam que a app abre em multitarefa por predefinição. A escolha individual tem prioridade sobre a opção geral. O cadeado fica à esquerda.

O perfil é guardado por instalação da app e aplica-se a todos os seus contentores. Atua sobre as consultas diretas a `uname` e `hw.machine` no código da app de 64 bits e das bibliotecas nela incluídas. Outras consultas podem devolver o modelo real. A versão do sistema, os identificadores pessoais, o ecrã e as capacidades físicas mantêm-se. A opção não se aplica ao emulador de 32 bits nem ao SideStore integrado. Consulta a [lista de modelos do DeviceKit](https://github.com/devicekit/DeviceKit/blob/master/Source/Device.generated.swift).

## Instalação e compilação

A compilação da Home produz apenas **LiveContainer-Home.ipa**. Faz uma cópia dos dados, usa o mesmo método de assinatura e mantém as extensões para a multitarefa. As versões anteriores continuam na secção **Releases**.

Na branch `feature/home-folders`, usa o workflow **LiveContainer Home** no Codemagic para compilar e verificar o IPA. Os workflows **Launcher tests iOS 18** e **Launcher tests iOS 26** testam o Launcher no simulador e guardam as capturas, sem gerar pacotes de instalação. Os workflows **Home motion iOS 18** e **Home motion iOS 26** limitam os testes à navegação, arrasto, atualização de ecrã, vidro e fundos. O workflow **Home swipe release iOS 18** verifica a transição após largar o dedo e as interações adjacentes. A configuração do GitHub Actions fica disponível para execução manual.

Para compilar numa cópia Git limpa em macOS com Xcode 26.3 ou posterior, inicializa os submódulos e executa `bash HomeBuild/build.sh`. Os testes de lógica também correm em Linux com Swift e Python 3 através de `bash HomeTests/run.sh`. A [lista de testes em dispositivo](HomeTests/DEVICE.md) identifica o que ainda exige verificação em iPhone ou iPad.

---

## Documentação original

Os exemplos, imagens e ligações de transferência abaixo dizem respeito ao projeto original.

<div align="center">
   <img width="217" height="217" src="./screenshots/livecontainer_icon.png" alt="Logo">
</div>
   

<div align="center">
  <h1><b>LiveContainer</b></h1>
  <p><i>An app launcher that runs iOS apps without actually installing them! </i></p>
</div>
<h6 align="center">

Crowdin Project: [![Crowdin](https://badges.crowdin.net/livecontainer/localized.svg)](https://crowdin.com/project/livecontainer) &nbsp;| &nbsp; Documentation:[livecontainer.github.io](https://livecontainer.github.io/docs/intro)

# LiveContainer

- LiveContainer is an app launcher (not emulator or hypervisor) that allows you to run iOS apps inside it.
- Allows you to install unlimited apps (3 app/10 app id free developer account limit does not apply here) with only one app & app id. You can also have multiple versions of an app installed with multiple data containers.
- (Below iOS 26) When JIT is available, codesign is entirely bypassed, no need to sign your apps before installing. Otherwise, your app will be signed with the same certificate used by LiveContainer.

> [!CAUTION]
> **Important Notice Regarding Third-Party Builds of LiveContainer**
>
> We have recently noticed the appearance of certain closed-source third-party builds of LiveContainer. Please be aware that all your apps are installed within LiveContainer, which means these third-party builds **have full access to your data, including sensitive information such as keychain items and login credentials**. 
> 
> Furthermore, please note that we do not provide any support for issues of these third-party builds.


# Installation
**LiveContainer comes with a standalone version and a version with built-in SideStore. [Please read the install guide here](https://livecontainer.github.io/docs/installation)**

If you encounter any issue please [read our FAQ here](https://livecontainer.github.io/docs/faq)

### Standalone 
<table>
<tr>
<td>
Stable
</td>
<td>
<a href="https://stikstore.app/altdirect/?url=https://github.com/LiveContainer/LiveContainer/releases/download/1.0/apps.json&exclude=livecontainer" target="_blank">
   <img src="https://raw.githubusercontent.com/StikStore/altdirect/refs/heads/main/assets/png/AltSource_Blue.png" alt="Add AltSource" width="200"/>
</a>
</td>
<td>
<a href="https://github.com/LiveContainer/LiveContainer/releases/latest/download/LiveContainer.ipa" target="_blank">
   <img src="https://raw.githubusercontent.com/StikStore/altdirect/refs/heads/main/assets/png/Download_Blue.png" alt="Download .ipa" width="200"/>
</a>
</td>
</tr>
<tr>
<td>
Nightly
</td>
<td>
<a href="https://stikstore.app/altdirect/?url=https://github.com/LiveContainer/LiveContainer/releases/download/nightly/apps_nightly.json&exclude=livecontainer" target="_blank">
   <img src="https://raw.githubusercontent.com/StikStore/altdirect/refs/heads/main/assets/png/AltSource_Blue.png" alt="Add AltSource" width="200"/>
</a>
</td>
<td>
<a href="https://github.com/LiveContainer/LiveContainer/releases/download/nightly/LiveContainer.ipa" target="_blank">
   <img src="https://raw.githubusercontent.com/StikStore/altdirect/refs/heads/main/assets/png/Download_Blue.png" alt="Download .ipa" width="200"/>
</a>
</td>
</tr>
</table>

### LiveContainer+SideStore
|Stable|Nightly|
|:-:|:-:|
|<a href="https://github.com/LiveContainer/LiveContainer/releases/latest/download/LiveContainer+SideStore.ipa" target="_blank"><img src="https://raw.githubusercontent.com/StikStore/altdirect/refs/heads/main/assets/png/Download_Blue.png" alt="Download .ipa" width="200" /></a>|<a href="https://github.com/LiveContainer/LiveContainer/releases/download/nightly/LiveContainer+SideStore.ipa" target="_blank"><img src="https://raw.githubusercontent.com/StikStore/altdirect/refs/heads/main/assets/png/Download_Blue.png" alt="Download .ipa" width="200" /></a>|


## Requirements

- iOS/iPadOS 15+
   + Multitasking requires iOS/iPadOS 16.0+
- AltStore 2.0+ / SideStore 0.6.0+


# Features & Guides

### Installing Apps
- Open LiveContainer, tap the plus icon in the upper right hand corner and select IPA files to install.
- Choose the app you want to open in the next launch.
- You can long-press the app to manage it.

### [Add Apps to Home Screen](https://livecontainer.github.io/docs/guides/add-to-home-screen)

### [Multiple LiveContainers](https://livecontainer.github.io/docs/guides/multiple-livecontainers)
Using multiple LiveContainers allows you to run multiples different apps simultaneously, with *almost* seamless data transfer between the LiveContainers.

### [Multitasking](https://livecontainer.github.io/docs/guides/multitask)
You can now launch multiple apps simultaneously in in-app virtual windows. These windows can be resized, scaled, and even displayed using the native Picture-in-Picture (PiP) feature. On iPads, apps can run in native window mode, displaying each app in a separate system window. And if you wish, you can choose to run apps in multitasking mode by default in settings.

To use multitasking, hold its banner and tap **"Multitask"**. You can also make Multitask the default launch mode in settings.

>[!Note]
>1. To use multitasking, ensure you select **"Keep App Extensions"** when installing via SideStore/AltStore.  
>2. If you want to enable JIT for multitasked apps, you’ll need a JIT enabler that supports attaching by PID. (StikDebug)

### [JIT Support](https://livecontainer.github.io/docs/guides/jit-support)
### [Installing external tweaks](https://livecontainer.github.io/docs/guides/tweaks)
### [Multiple Containers/External Containers](https://livecontainer.github.io/docs/guides/containers-and-external-data)
### [Hiding Apps](https://livecontainer.github.io/docs/guides/lock-app)

### Fix File Picker & Local Notification
Some apps may experience issues with their file pickers or not be able to apply for notification permission in LiveContainer. To resolve this, enable "Fix File Picker" & "Fix Local Notifications" accordingly in the app-specific settings.

### "Open In App" Support
- You can simply share a URL or a file to app simply by using iOS's native share sheet. In share sheet, select LiveContainer, and LiveContainer will ask you which app you'd like to open that URL/file in.
- What's more, you also can tap the link icon in the top-right corner of the "Apps" tab and input the URL. LiveContainer will detect the appropriate app and ask if you want to launch it.

## Compatibility
Unfortunately, not all apps work in LiveContainer, so we have a [compatibility list](https://github.com/LiveContainer/LiveContainer/labels/compatibility) to tell if there is apps that have issues. If they aren't on this list, then it's likely going run. However, if it doesn't work, please make an [issue](https://github.com/LiveContainer/LiveContainer/issues/new/choose) about it.

## Building
Open Xcode, edit `DEVELOPMENT_TEAM[config=Debug]` in `xcconfigs/Global.xcconfig` to your team id and compile.

## Project structure
### Main executable
- Core of LiveContainer
- Contains the logic of setting up guest environment and loading guest app.
- If no app is selected, it loads LiveContainerSwiftUI.

### LiveContainerSwiftUI
- SwiftUI rewrite of LiveContainerUI (by @hugeBlack)
- Language file `Localizable.xcstrings` is in here for multilingual support. To help us translate LiveContainer, please visit [our crowdin project](https://crowdin.com/project/livecontainer)

### MultitaskSupport
- Contains the implementation of multitasking feature.
- Based on [FrontBoardAppLauncher](https://github.com/khanhduytran0/FrontBoardAppLauncher)

### SideStore
- Supporting code for SideStore's app refreshing integration

### TweakLoader
- A simple tweak injector, which loads CydiaSubstrate and loads tweaks.
- Injected to every app you install in LiveContainer.

### codesign
- Uses Apple's Security.framework to sign apps and tweaks on-device.

## How does it work?

### Patching guest executable
- Patch `__PAGEZERO` segment:
  + Change `vmaddr` to `0xFFFFC000` (`0x100000000 - 0x4000`)
  + Change `vmsize` to `0x4000`
- Change `MH_EXECUTE` to `MH_DYLIB`.
- Inject a load command to load `TweakLoader.dylib`

### Patching `@executable_path`
- Hook `dyld4::APIs::_NSGetExecutablePath`
- Call `_NSGetExecutablePath`
- Replace `config.process.mainExecutablePath`
  - Calculate address of `config.process.mainExecutablePath` using `dyld4::APIs` instance (passed as first parameter)
  - Use `builtin_vm_protect` or TPRO unlock to make it writable
  - Replace the address with one we have control of
- Put the original `dyld4::APIs::_NSGetExecutablePath` back

> Old Method
>- Call `_NSGetExecutablePath` with an invalid buffer pointer input -> SIGSEGV
>- Do some [magic stuff](https://github.com/khanhduytran0/LiveContainer/blob/5ef1e6a/main.m#L74-L115) to overwrite the contents of executable_path.

### Patching `NSBundle.mainBundle`
- This property is overwritten with the guest app's bundle.

### Bypassing Library Validation
- JIT is optional to bypass codesigning. In JIT-less mode, all executables are signed so this does not apply.
- Derived from [Restoring Dyld Memory Loading](https://blog.xpnsec.com/restoring-dyld-memory-loading)

### dlopening the executable
- Call `dlopen` with the guest app's executable
- TweakLoader loads all tweaks in the selected folder
- Find the entry point
- Jump to the entry point
- The guest app's entry point calls `UIApplicationMain` and start up like any other iOS apps.

### Multi-Account support & Keychain Semi-Separation
[128 keychain access groups](./entitlements.xml) are created and LiveContainer allocates them randomly to each container of the same app. So you can create 128 container with different keychain access groups.

## Limitations
- Entitlements from the guest app are not applied to the host app. This isn't a big deal since sideloaded apps requires only basic entitlements.
- App Permissions are globally applied.
- Guest app containers are not sandboxed. This means one guest app can access other guest apps' data.
- App extensions aren't supported. they cannot be registered because: LiveContainer is sandboxed, SpringBoard doesn't know what apps are installed in LiveContainer, and they take up App ID.
- Multitasking can be achieved by using multiple LiveContainer and the multitasking feature. However, while we were able to fix physical keyboard input issue on iPadOS (https://github.com/LiveContainer/LiveContainer/issues/524), iPhone Mirroring uses different checks which still broke it (https://github.com/LiveContainer/LiveContainer/issues/793).
- Remote push notification will not work
- Querying custom URL schemes might not work(?)

## TODO
- Use ChOma instead of custom MachO parser

## License
[GNU Affero General Public License v3.0](https://github.com/LiveContainer/LiveContainer/blob/main/LICENSE)

## Credits
- [xpn's blogpost: Restoring Dyld Memory Loading](https://blog.xpnsec.com/restoring-dyld-memory-loading)
- [LinusHenze's CFastFind](https://github.com/pinauten/PatchfinderUtils/blob/master/Sources/CFastFind/CFastFind.c): [MIT license](https://github.com/pinauten/PatchfinderUtils/blob/master/LICENSE)
- [litehook](https://github.com/opa334/litehook): [MIT license](https://github.com/opa334/litehook/blob/main/LICENSE)
- @haxi0 & @m1337v for icon
- @Vishram1123 for the initial shortcut implementation.
- @hugeBlack for SwiftUI contribution
- @Staubgeborener for automatic AltStore/SideStore source updater
- @fkunn1326 for improved app hiding
- @slds1 for dynamic color feature
- @Vishram1123 for iOS 26+ JIT Script Support
- @StephenDev0 for AltStore source support
- @SideStore for P12 pasring code
- @claration for original Security.framework signer implementation
