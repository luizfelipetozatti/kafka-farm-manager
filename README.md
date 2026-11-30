# Kafka Farm Manager

CLI para Windows que gerencia uma instalação **local** do Apache Kafka e, opcionalmente, inicia o Kafbat UI. O objetivo é permitir que cada desenvolvedor tenha seu próprio broker para testes, sem depender de pods ou clusters compartilhados.

## Preparação automática

Depois de clonar o repositório, basta ter **Git e JDK 21** instalados. O Windows fornece PowerShell e, nas versões atuais do Windows 10/11, também o utilitário `tar.exe`, usados pelo instalador.

Na raiz do projeto, execute:

```cmd
setup.cmd
```

O instalador prepara o ambiente local em `.runtime/` e executa o build do projeto. Ele:

1. Confere se há um JDK 21 completo (incluindo `javac`).
2. Baixa Apache Kafka 4.4.0 e valida o SHA-512 publicado pelo Apache.
3. Extrai o Kafka em `.runtime/kafka_2.13-4.4.0`.
4. Gera a configuração de um broker KRaft local nas portas 19092 e 19093.
5. Gera um UUID e formata o armazenamento KRaft somente na primeira preparação. Se a pasta de dados não estiver vazia e não tiver `meta.properties`, interrompe a preparação em vez de formatá-la às cegas.
6. Baixa Kafbat UI 1.4.2 e valida o SHA-256 do artefato publicado na release oficial.
7. Cria a configuração local do Kafbat UI, vinculada a `127.0.0.1:8080`.
8. Baixa Apache Maven 3.10.2, valida seu SHA-512 e o extrai em `.runtime/maven/`.
9. Cria `application.yml` a partir de `application.yml.example`, se ainda não existir.
10. Executa `mvn clean test package` e gera o Fat JAR.

Os downloads são feitos por HTTPS usando os certificados confiáveis do Windows. O instalador **não desativa a validação SSL** e não exige instalação global do Maven. O comando `setup.cmd` inicia o PowerShell com política de execução restrita apenas ao processo do instalador; não altera a política global ou do usuário.

### Pré-requisitos e acesso à rede

- Windows 10/11, com PowerShell e `tar.exe`.
- Git instalado.
- JDK 21 (JDK completo, não apenas JRE), disponível no `PATH`.
- Acesso HTTPS aos domínios oficiais `downloads.apache.org`, `dlcdn.apache.org`, `github.com` e aos repositórios Maven utilizados pelo build.

Em rede corporativa, o proxy ou a inspeção HTTPS pode bloquear algum download. Nesse caso, solicite à TI a liberação dos domínios ou a instalação da CA corporativa no repositório de certificados confiáveis do Windows. Não use `sslVerify=false`.

## 1. Versões fixadas

| Componente | Versão | Distribuição / finalidade |
|---|---:|---|
| Java JDK | 21 | Compilar o gerenciador e executar Kafka/Kafbat UI |
| Apache Kafka | 4.4.0 | Binário Scala 2.13 |
| Kafbat UI | 1.4.2 | Interface web, compatível com Java 21 |
| Apache Maven | 3.10.2 | Baixado localmente pelo instalador |

As versões são fixadas para que todos os desenvolvedores reproduzam o mesmo ambiente.

**Por que Kafbat UI 1.4.2?** O Kafbat UI 1.5.1 passou a usar Java 25 no build. Como o gerenciador inicia a UI com o mesmo Java 21, o projeto fixa a versão 1.4.2. Não atualize essa versão sem revisar a compatibilidade de Java e a forma de inicialização da UI.

### Downloads oficiais e referências

- [Eclipse Temurin JDK 21](https://adoptium.net/temurin/releases/?version=21)
- [Apache Kafka 4.4.0 — downloads](https://kafka.apache.org/community/downloads/)
- [Apache Kafka 4.4.0 — binário Scala 2.13](https://downloads.apache.org/kafka/4.4.0/kafka_2.13-4.4.0.tgz)
- [Apache Kafka 4.4.0 — SHA-512](https://downloads.apache.org/kafka/4.4.0/kafka_2.13-4.4.0.tgz.sha512)
- [Kafbat UI 1.4.2 — release](https://github.com/kafbat/kafka-ui/releases/tag/v1.4.2)
- [Kafbat UI 1.4.2 — JAR](https://github.com/kafbat/kafka-ui/releases/download/v1.4.2/api-v1.4.2.jar)
- [Apache Maven 3.10.2 — binário](https://dlcdn.apache.org/maven/maven-3/3.10.2/binaries/apache-maven-3.10.2-bin.tar.gz)
- [Apache Maven 3.10.2 — SHA-512](https://dlcdn.apache.org/maven/maven-3/3.10.2/binaries/apache-maven-3.10.2-bin.tar.gz.sha512)

## 2. Clonar o repositório

Escolha uma pasta na qual seu usuário tenha permissão de escrita:

```cmd
cd /d %USERPROFILE%
mkdir repos
cd repos
git clone https://github.com/luizfelipetozatti/kafka-farm-manager.git
cd kafka-farm-manager
```

Se a pasta `repos` já existir, não execute novamente o `mkdir`; apenas entre nela.

Se o Git apresentar `could not create work tree dir ... Permission denied`, clone em uma pasta do perfil do usuário, como `%USERPROFILE%\repos`, em vez de uma pasta protegida.

Em algumas redes corporativas, o Git pode apresentar `SSL certificate problem: self-signed certificate in certificate chain`. Quando a infraestrutura corporativa já instala a CA de inspeção HTTPS no Windows, configure o Git for Windows para usar os certificados do Windows:

```cmd
git config --global http.sslBackend schannel
```

O instalador PowerShell também utiliza os certificados confiáveis do Windows. Se a CA corporativa não estiver instalada, peça orientação à TI. Não desative a validação SSL.

## 3. Executar a preparação

Na raiz de `kafka-farm-manager`, execute:

```cmd
setup.cmd
```

O processo pode demorar conforme a conexão, pois baixa os binários do Kafka e do Kafbat UI e também resolve as dependências Maven. Ao final, o script informa `PREPARACAO CONCLUIDA` e o build deve terminar com `BUILD SUCCESS`.

O instalador é idempotente para o uso normal:
- Arquivos já baixados são reutilizados após validação de checksum.
- O diretório KRaft só é formatado quando ainda não existe `meta.properties` e a pasta de dados está vazia.
- Dados e configuração Kafka já formatados são preservados em novas execuções.
- Um `application.yml` existente nunca é sobrescrito.
- O arquivo original `server.properties` da distribuição é preservado como `server.properties.apache-default` antes da configuração local inicial.

Se o instalador falhar, leia a mensagem mostrada no terminal, corrija o pré-requisito ou a conectividade e execute `setup.cmd` novamente.

## 4. Configuração local

O instalador cria `application.yml` a partir de `application.yml.example`. O exemplo usa caminhos relativos ao diretório do repositório:

```yaml
kafka:
  home: .runtime/kafka_2.13-4.4.0
  host: 127.0.0.1
  port: 19092
  heapMin: 512M
  heapMax: 512M
  topicsFile: kafka-topics.yml
  startupTimeoutSeconds: 120

ui:
  enabled: true
  jar: .runtime/kafka-ui/api-v1.4.2.jar
  host: 127.0.0.1
  port: 8080
  startupTimeoutSeconds: 90
```

Normalmente, não é necessário alterar esses caminhos. Ajuste memória, portas ou desative a UI (`enabled: false`) se sua máquina precisar de outra configuração. Se o arquivo `application.yml` já existir, o instalador o preserva; atualize-o manualmente quando necessário.

A configuração KRaft gerada pelo instalador fica em `.runtime/kafka_2.13-4.4.0/config/server.properties`. Ela utiliza:
- Broker PLAINTEXT em `127.0.0.1:19092`.
- Controller KRaft em `127.0.0.1:19093`.
- Dados em `.runtime/kafka-data`.
- Um único nó combinado broker/controller, adequado para desenvolvimento local.

O armazenamento KRaft recebe um UUID próprio e é formatado automaticamente uma única vez. Não apague `.runtime/kafka-data` se quiser preservar mensagens e tópicos locais.

## 5. Executar o gerenciador

Execute os comandos a partir da raiz do repositório.

### Ver ajuda

```cmd
java -jar target\kafka-farm-manager-1.0.0.jar --help
```

### Verificar o status

```cmd
java -jar target\kafka-farm-manager-1.0.0.jar status
```

### Iniciar Kafka, tópicos e Kafbat UI

```cmd
java -jar target\kafka-farm-manager-1.0.0.jar start
```

O comando verifica se o broker responde em `127.0.0.1:19092`, inicia o processo Kafka se necessário, aguarda o broker ficar disponível, cria os tópicos ausentes e inicia o Kafbat UI se habilitado.

### Criar/verificar os tópicos novamente

```cmd
java -jar target\kafka-farm-manager-1.0.0.jar topics
```

Os tópicos são definidos em `kafka-topics.yml`. O arquivo inicial contém exemplos para input, output, DLQ, request, response e retry. Ajuste os nomes e a quantidade de partições conforme a necessidade dos testes locais.

### Abrir o Kafbat UI

Depois de iniciar os serviços, acesse:

http://127.0.0.1:8080

A configuração gerada deixa a interface vinculada ao loopback (`127.0.0.1`) e aponta somente para o Kafka local. A autenticação da UI está desabilitada nesse cenário de desenvolvimento; não exponha a interface à rede corporativa ou à internet.

### Parar os serviços

```cmd
java -jar target\kafka-farm-manager-1.0.0.jar stop
```

O comando tenta encerrar primeiro o Kafbat UI e depois o Kafka. O gerenciador aguarda até 15 segundos pelo encerramento de cada processo e pode forçar o término se o processo não encerrar nesse intervalo. Não execute `stop` enquanto houver processamento local importante em andamento.

## 6. Estrutura local gerada

A pasta `.runtime/` é criada pelo instalador e ignorada pelo Git:

```text
.runtime/
  downloads/                 # downloads temporarios/verificados
  kafka_2.13-4.4.0/           # distribuicao Kafka extraida
    config/server.properties
    config/server.properties.apache-default
    libs/
    manager/
      kafka.pid
      kafbat-ui.pid
    logs/
      manager-kafka.log
      manager-kafbat-ui.log
  kafka-data/                 # dados locais KRaft; nao compartilhar
  kafka-ui/
    api-v1.4.2.jar
    application-local.yml
  maven/
    apache-maven-3.10.2/
```

Outros arquivos importantes do projeto:
- `application.yml`: configuração individual da máquina; ignorada pelo Git.
- `application.yml.example`: modelo versionado.
- `kafka-topics.yml`: definição dos tópicos locais.
- `target\kafka-farm-manager-1.0.0.jar`: Fat JAR criado pelo Maven.

Cada desenvolvedor deve ter seus próprios binários, configuração e diretório de dados. Não compartilhe `.runtime/kafka-data` nem copie o diretório de dados de uma máquina para outra.

## 7. Portas utilizadas

| Serviço | Endereço | Finalidade |
|---|---|---|
| Kafka PLAINTEXT | 127.0.0.1:19092 | Aplicações e Kafbat UI |
| Kafka Controller | 127.0.0.1:19093 | Controle interno KRaft |
| Kafbat UI | http://127.0.0.1:8080 | Interface web local |

As portas precisam estar livres antes do primeiro start. Para verificar conflitos no Windows:

```cmd
netstat -ano | findstr :19092
netstat -ano | findstr :19093
netstat -ano | findstr :8080
```

## 8. Por que o gerenciador inicia o Kafka diretamente pela JVM?

O Kafka Farm Manager inicia o broker chamando diretamente a classe principal `kafka.Kafka`, usando como classpath os JARs distribuídos na pasta `<kafka.home>\libs`. Essa decisão evita depender da cadeia de scripts `.bat` do Kafka no Windows.

Na distribuição Apache Kafka 4.4.0, o script oficial `bin\windows\kafka-server-start.bat` consulta a arquitetura do Windows por meio do comando `wmic` para definir os parâmetros de memória padrão da JVM. O WMIC pode não estar disponível em algumas instalações atuais do Windows ou pode ser restringido pelo ambiente corporativo. Quando isso acontece, o script pode falhar antes de iniciar o broker.

Para evitar essa dependência, o gerenciador monta o comando Java diretamente e define explicitamente os parâmetros de memória configurados em `application.yml` (`heapMin` e `heapMax`). Ele também inicia o processo de forma que possa registrar seu PID e direcionar a saída para `<kafka.home>\logs\manager-kafka.log`.

Na prática, o gerenciador continua executando o **Kafka oficial** — não é uma implementação alternativa do broker. A diferença está somente na forma de inicialização: em vez de chamar `kafka-server-start.bat`, executa `java ... kafka.Kafka <server.properties>`.

Referência: [script oficial kafka-server-start.bat do Apache Kafka 4.4.0](https://github.com/apache/kafka/blob/4.4.0/bin/windows/kafka-server-start.bat).

## 9. Solução de problemas

**JDK 21 não encontrado ou versão diferente**

Execute `java -version` e `javac -version`. Instale o JDK 21, ajuste o `PATH` e abra um novo terminal. O instalador não baixa nem instala o JDK.

**tar.exe não encontrado**

O instalador utiliza o `tar.exe` incluído nas versões atuais do Windows 10/11 para extrair os arquivos `.tgz`. Atualize o Windows ou peça à TI que disponibilize uma ferramenta de extração compatível.

**Download bloqueado ou erro SSL**

Os downloads utilizam HTTPS e a cadeia confiável do Windows. Solicite à TI a liberação de `downloads.apache.org`, `dlcdn.apache.org`, `github.com` e dos repositórios Maven necessários, ou a instalação da CA corporativa. Não desative a validação de certificados.

**Checksum inválido**

O arquivo baixado é removido quando a verificação falha. Execute `setup.cmd` novamente; se persistir, verifique proxy, antivírus ou inspeção de tráfego com a TI.

**Build Maven falha**

Confira a mensagem do Maven e a conectividade com os repositórios de dependências. Os logs do build aparecem no terminal. O Maven utilizado fica em `.runtime\maven\apache-maven-3.10.2`.

**Kafka permanece OFFLINE ou o comando start falha**

Confira se as portas 19092 e 19093 estão livres e consulte `.runtime\kafka_2.13-4.4.0\logs\manager-kafka.log`. Se houve uma formatação KRaft interrompida, não apague nem formate novamente os dados sem avaliar se há conteúdo a preservar.

**Kafbat UI não inicia**

Confirme que o JAR existe em `.runtime\kafka-ui\api-v1.4.2.jar`, que a porta 8080 está livre e consulte `.runtime\kafka_2.13-4.4.0\logs\manager-kafbat-ui.log`.

## 10. Cuidados de uso

- Use este projeto somente para uma instância Kafka local de desenvolvimento.
- Mantenha os listeners vinculados a `127.0.0.1`; não configure endereços de clusters de homologação, produção ou pods compartilhados.
- Cada desenvolvedor deve ter diretório de instalação, diretório de dados KRaft e UUID de cluster próprios.
- Não compartilhe arquivos de dados do Kafka entre máquinas.
- O gerenciador controla processos registrados nos arquivos PID. Se um processo for encerrado externamente, pode sobrar um PID desatualizado.
- O comando `stop` pode recorrer ao encerramento forçado após 15 segundos; valide esse comportamento antes de utilizá-lo durante qualquer processamento que precise preservar.

---

Projeto: https://github.com/luizfelipetozatti/kafka-farm-manager
