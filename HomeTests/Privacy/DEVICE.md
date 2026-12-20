# Validação num iPhone de testes

**Estado inicial · pendente.** Usar apps de teste próprias com uma extensão,
duas instalações e dois contentores A e B por instalação. Usar dados fictícios
e uma cópia descartável dos dados da 1.1.2. Registar a revisão, versão do iOS,
modo de execução e resultado. Omitir valores de credenciais e identificadores.

| Ensaio | Procedimento | Critério de aceitação |
|---|---|---|
| 1. Pedido rejeitado | Provocar um pedido inválido na app de teste, nos quatro métodos SecItem e na criação de chaves. | O erro é devolvido sem nova tentativa com o grupo original. Os itens de B ficam intactos. |
| 2. Exclusividade | Gravar valores distintos com o mesmo serviço e conta nos quatro contentores. Reabrir em ordem inversa e em duas janelas. | Cada contentor só lê o próprio valor. Uma criação simultânea pode pedir nova tentativa e nunca reutiliza outra reserva. |
| 3. Extensões | Gravar na app e ler na sua extensão. Fazer o inverso e repetir em B. | App e extensão usam a mesma reserva. B não observa os valores de A. Uma configuração divergente impede o arranque da extensão. |
| Migração | Abrir uma cópia da 1.1.2 com grupos antigos ocupados e nomes de pasta repetidos em locais distintos. | Não há eliminação de itens antigos nem adoção de grupos por cópia de metadados. O IDFV configurado mantém-se. |
| Reposição | Tentar repor A com a extensão aberta, depois fechar os processos e repetir. | A primeira tentativa é recusada. Depois só A fica vazio. B mantém os dados mesmo depois de reiniciar o iPhone. |
| Ficheiros | Criar marcadores em Documents, preferências, tmp, cookies e App Groups. Repetir em multitarefa e após uma atualização. | Os marcadores ficam separados com isolamento ativo. O modo de partilha só afeta o App Group configurado. |
| Armazenamento externo | Abrir um contentor externo, testar a indisponibilidade da autorização e voltar a ligá-lo. | Uma autorização inválida não abre outro contentor com o mesmo nome. |
| Falha de assinatura | Usar uma compilação de teste com grupos insuficientes. | O arranque falha de forma controlada e não usa o grupo por omissão. |
| Configuração | Alternar um módulo opcional em A e mudar o perfil com uma janela aberta. | Só o lançamento seguinte usa a nova revisão. B permanece independente. |
| Compatibilidade | Repetir com e sem TweakLoader, abrir a Home e o SideStore integrado. | As proteções obrigatórias funcionam nos convidados. A navegação e o SideStore continuam operacionais. |

A suite automática em macOS usa um substituto em memória para as operações
da Keychain. O teste de regressão do código identifica os três padrões da
versão anterior. Nenhum destes resultados substitui os ensaios acima.
