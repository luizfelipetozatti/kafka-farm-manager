# Kafka Farm Manager

CLI para Windows que gerencia uma instalação **local** do Apache Kafka e, opcionalmente, inicia o Kafbat UI. O objetivo é permitir que cada desenvolvedor tenha seu próprio broker para testes, sem depender de pods ou clusters compartilhados.

## Por que o gerenciador inicia o Kafka diretamente pela JVM?

O Kafka Farm Manager inicia o broker chamando diretamente a classe principal `kafka.Kafka`, usando como classpath os JARs distribuídos na pasta `<kafka.home>\libs`. Essa decisão evita depender da cadeia de scripts `.bat` do Kafka no Windows.

Na distribuição Apache Kafka 4.4.0, o script oficial `bin\windows\kafka-server-start.bat` consulta a arquitetura do Windows por meio do comando `wmic` para definir os parâmetros de memória padrão da JVM. O WMIC pode não estar disponível em algumas instalações atuais do Windows ou pode ser restringido pelo ambiente corporativo. Quando isso acontece, o script pode falhar antes de iniciar o broker.

Para evitar essa dependência, o gerenciador monta o comando Java diretamente e define explicitamente os parâmetros de memória configurados em `application.yml` (`heapMin` e `heapMax`). Ele também inicia o processo de forma que possa registrar seu PID e direcionar a saída para `<kafka.home>\logs\manager-kafka.log`.

Na prática, o gerenciador continua executando o **Kafka oficial** — não é uma implementação alternativa do broker. A diferença está somente na forma de inicialização: em vez de chamar `kafka-server-start.bat`, executa `java ... kafka.Kafka <server.properties>`.

Referência: [script oficial kafka-server-start.bat do Apache Kafka 4.4.0](https://github.com/apache/kafka/blob/4.4.0/bin/windows/kafka-server-start.bat).

## 1. Versões utilizadas

Use estas versões para reproduzir o ambiente validado neste projeto:

| Componente | Versão | Observação |
|---|---:|---|
| Java JDK | 21 | Necessário para compilar e executar o gerenciador |
| Apache Kafka | 4.4.0 | Distribuição binária Scala 2.13 |
| Kafbat UI | 1.4.2 | Compatível com Java 21 |
| Maven | 3.9 ou superior | Necessário somente para compilar o projeto |
| Git | versão atual | Para clonar o repositório |

**Atenção à versão do Kafbat UI:** a versão 1.5.1 é mais recente, mas seu build passou a usar Java 25. Este gerenciador inicia o Kafbat UI usando o mesmo Java com que ele próprio está sendo executado. Portanto, para manter todo o ambiente em Java 21, use o Kafbat UI 1.4.2. Não substitua pelo 1.5.1 sem antes adaptar o gerenciador para iniciar a UI com um Java separado.

## 2. Downloads oficiais

Baixe os componentes diretamente das páginas oficiais:

- **Java JDK 21 – Eclipse Temurin:** https://adoptium.net/temurin/releases/?version=21
- **Apache Kafka 4.4.0 – página oficial de downloads:** https://kafka.apache.org/community/downloads/
- **Kafka 4.4.0 – arquivo binário Scala 2.13:** https://www.apache.org/dyn/closer.cgi?path=/kafka/4.4.0/kafka_2.13-4.4.0.tgz
- **Kafbat UI 1.4.2 – release oficial:** https://github.com/kafbat/kafka-ui/releases/tag/v1.4.2
- **Kafbat UI 1.4.2 – download direto do JAR:** https://github.com/kafbat/kafka-ui/releases/download/v1.4.2/api-v1.4.2.jar
- **Apache Maven:** https://maven.apache.org/download.cgi
- **Git for Windows:** https://git-scm.com/download/win

O arquivo do Kafka é `.tgz`, não `.zip`. No Windows, extraia com 7-Zip ou com o comando `tar -xzf` disponível nas versões atuais do Windows.

## 3. Instalar e validar o Java

Instale o JDK 21. Abra um novo CMD e verifique:

```cmd
java -version
javac -version
```

Os dois comandos devem indicar a versão 21. O Maven também precisa usar esse JDK:

```cmd
mvn -version
```

Confira se a saída do Maven mostra Java 21. Se aparecer outra versão, ajuste o `JAVA_HOME` e o `PATH` de acordo com o padrão permitido pela sua equipe de infraestrutura.

## 4. Baixar e extrair o Kafka

1. Baixe o binário `kafka_2.13-4.4.0.tgz` pelo link oficial acima.
2. Extraia o conteúdo para uma pasta local. Exemplo:

```text
C:\dev\kafka
```

3. Confirme que a pasta extraída contém pelo menos:

```text
C:\dev\kafka
  ├── bin
  ├── config
  └── libs
```

O arquivo de configuração utilizado pelo gerenciador será:

```text
C:\dev\kafka\config\server.properties
```

### 4.1. Configurar o Kafka para uso local

Abra `C:\dev\kafka\config\server.properties` e ajuste as propriedades abaixo. Não apague as demais configurações do arquivo:

```properties
controller.quorum.bootstrap.servers=localhost:19093

listeners=PLAINTEXT://127.0.0.1:19092,CONTROLLER://127.0.0.1:19093

advertised.listeners=PLAINTEXT://127.0.0.1:19092,CONTROLLER://127.0.0.1:19093

log.dirs=C:/dev/kafka/data/kraft-combined-logs
```

Mantenha as demais propriedades KRaft do arquivo oficial, especialmente `process.roles`, `node.id`, `inter.broker.listener.name` e `controller.listener.names`.

Crie a pasta de dados usada no exemplo:

```cmd
mkdir C:\dev\kafka\data\kraft-combined-logs
```

Se você extraiu o Kafka em outro diretório, ajuste `log.dirs` para esse caminho. Cada desenvolvedor deve usar sua própria pasta de dados local.

### 4.2. Inicializar o armazenamento KRaft (somente na primeira instalação)

O Kafka 4.4.0 usa KRaft. Antes do primeiro start, o diretório de dados precisa ser formatado. Abra o CMD na pasta do Kafka:

```cmd
cd /d C:\dev\kafka
bin\windows\kafka-storage.bat random-uuid
```

Copie o UUID retornado e execute o comando abaixo, substituindo `COLE_O_UUID_AQUI`:

```cmd
bin\windows\kafka-storage.bat format --standalone -t COLE_O_UUID_AQUI -c config\server.properties
```

Faça essa formatação **uma única vez por diretório de dados**. Não formate novamente um diretório que já contenha dados Kafka que você deseja preservar. Se tiver dúvidas sobre um diretório existente, pare e valide antes com a equipe.

## 5. Baixar e configurar o Kafbat UI

1. Baixe o arquivo `api-v1.4.2.jar` do release oficial do Kafbat UI.
2. Crie uma pasta local:

```cmd
mkdir C:\dev\kafka-ui
```

3. Coloque o JAR nessa pasta e renomeie para:

```text
C:\dev\kafka-ui\kafbat-ui.jar
```

4. Na mesma pasta do JAR, crie o arquivo `application-local.yml` com o conteúdo:

```yaml
server:
  address: 127.0.0.1
  port: 8080

kafka:
  clusters:
    - name: local
      bootstrapServers: 127.0.0.1:19092

dynamic.config.enabled: true

auth:
  type: DISABLED
```

Essa configuração registra na interface apenas o broker local. A autenticação está desabilitada para este cenário de desenvolvimento local; não exponha essa interface à rede corporativa ou à internet sem antes configurar autenticação e controles de acesso apropriados.

## 6. Clonar e compilar o Kafka Farm Manager

Escolha uma pasta na qual seu usuário tenha permissão de escrita. Exemplo:

```cmd
cd /d %USERPROFILE%
mkdir repos
cd repos
git clone https://github.com/luizfelipetozatti/kafka-farm-manager.git
cd kafka-farm-manager
```

Se a pasta `repos` já existir, não execute novamente o `mkdir`; apenas entre nela.

Em algumas redes corporativas, o Git pode apresentar o erro `SSL certificate problem: self-signed certificate in certificate chain`. Quando a infraestrutura corporativa utilizar a cadeia de certificados confiáveis do Windows, a configuração abaixo permite que o Git for Windows use o mecanismo de certificados do Windows:

```cmd
git config --global http.sslBackend schannel
```

Não desative a validação SSL com `http.sslVerify false`.

Com Java 21 e Maven instalados, compile e execute os testes:

```cmd
mvn clean test package
```

Ao final, o Maven deve mostrar `BUILD SUCCESS`. O Fat JAR será gerado em:

```text
target\kafka-farm-manager-1.0.0.jar
```

## 7. Configurar o gerenciador

Na raiz do repositório, copie o arquivo de exemplo:

```cmd
copy application.yml.example application.yml
```

Abra o novo `application.yml` e ajuste os caminhos para a instalação da sua máquina. Exemplo:

```yaml
kafka:
  home: C:/dev/kafka
  host: 127.0.0.1
  port: 19092
  heapMin: 512M
  heapMax: 512M
  topicsFile: kafka-topics.yml
  startupTimeoutSeconds: 120

ui:
  enabled: true
  jar: C:/dev/kafka-ui/kafbat-ui.jar
  host: 127.0.0.1
  port: 8080
  startupTimeoutSeconds: 90
```

- `kafka.home`: pasta raiz extraída do Kafka, onde ficam `libs`, `config` e `bin`.
- `kafka.port`: deve ser igual à porta PLAINTEXT definida no `server.properties` (neste guia, `19092`).
- `topicsFile`: caminho do YAML de tópicos. Caminho relativo é resolvido a partir da pasta do `application.yml`.
- `ui.jar`: caminho completo do JAR do Kafbat UI.
- `ui.enabled`: use `false` se quiser iniciar somente o Kafka.

O `application.yml` contém caminhos específicos da máquina e é ignorado pelo Git. Não o versione. Cada colega deve criar sua própria cópia a partir do exemplo.

## 8. Executar

Execute os comandos a partir da raiz do repositório, onde está o `application.yml`.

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

### Parar os serviços

```cmd
java -jar target\kafka-farm-manager-1.0.0.jar stop
```

O comando tenta encerrar primeiro o Kafbat UI e depois o Kafka. O gerenciador aguarda até 15 segundos pelo encerramento de cada processo e pode forçar o término se o processo não encerrar nesse intervalo. Portanto, não execute `stop` enquanto houver processamento local importante em andamento.

## 9. Estrutura e arquivos gerados

- `application.yml`: configuração local do gerenciador; não versionar.
- `application.yml.example`: modelo versionado para cada desenvolvedor.
- `kafka-topics.yml`: definição dos tópicos locais.
- `<kafka.home>\manager\kafka.pid`: PID do processo Kafka iniciado pelo gerenciador.
- `<kafka.home>\manager\kafbat-ui.pid`: PID do processo Kafbat UI iniciado pelo gerenciador.
- `<kafka.home>\logs\manager-kafka.log`: log de inicialização do Kafka.
- `<kafka.home>\logs\manager-kafbat-ui.log`: log de inicialização do Kafbat UI.

## 10. Portas utilizadas

| Serviço | Endereço | Finalidade |
|---|---|---|
| Kafka PLAINTEXT | 127.0.0.1:19092 | Conexão de aplicações e Kafbat UI |
| Kafka Controller | 127.0.0.1:19093 | Controle interno KRaft |
| Kafbat UI | http://127.0.0.1:8080 | Interface web |

As portas precisam estar livres. Para verificar um conflito no Windows:

```cmd
netstat -ano | findstr :19092
netstat -ano | findstr :19093
netstat -ano | findstr :8080
```

## 11. Solução de problemas

**Erro ao clonar: `fatal: could not create work tree dir ... Permission denied`**

Entre primeiro em uma pasta na qual seu usuário tenha permissão de escrita, como `%USERPROFILE%\repos`, e repita o clone.

**Erro SSL do Git: `self-signed certificate in certificate chain`**

Em ambiente corporativo com certificados instalados no Windows, tente `git config --global http.sslBackend schannel`. Não desative a validação SSL.

**Erro de versão Java ao abrir o Kafbat UI**

Confirme `java -version` e `mvn -version`. Este guia usa JDK 21 e Kafbat UI 1.4.2. O Kafbat UI 1.5.1 foi compilado para Java 25 e não deve ser usado com este setup Java 21.

**Kafka permanece OFFLINE ou o comando start falha**

Confira:
- se `kafka.home` aponta para a pasta correta;
- se existem `libs` e `config\server.properties` dentro dela;
- se o armazenamento KRaft foi formatado;
- se as portas 19092 e 19093 estão livres;
- se as propriedades de listener e controller no `server.properties` correspondem às portas do `application.yml`.

Consulte `<kafka.home>\logs\manager-kafka.log`.

**Kafbat UI não inicia**

Confira se o JAR existe no caminho configurado, se o `application-local.yml` está na mesma pasta do JAR e se a porta 8080 está livre. Consulte `<kafka.home>\logs\manager-kafbat-ui.log`.

**O status mostra Kafka ONLINE antes de executar start**

Já existe um broker respondendo na porta configurada. O gerenciador pode se conectar a esse broker em vez de iniciar outro processo. Confirme que o endereço pertence ao Kafka local que você pretende usar.

## 12. Cuidados de uso

- Use este projeto somente para uma instância Kafka local de desenvolvimento.
- Mantenha `host: 127.0.0.1` e os listeners locais conforme este guia.
- Não configure endereços de clusters de homologação, produção ou pods compartilhados.
- Cada desenvolvedor deve ter diretório de instalação, diretório de dados KRaft, UUID de cluster e arquivos de configuração próprios.
- Não compartilhe arquivos de dados do Kafka entre máquinas.
- O gerenciador controla processos registrados nos arquivos PID. Se um processo for encerrado externamente, pode sobrar um PID desatualizado.
- O comando `stop` pode recorrer ao encerramento forçado após 15 segundos; valide esse comportamento antes de utilizá-lo durante qualquer processamento que precise preservar.

---

Projeto: https://github.com/luizfelipetozatti/kafka-farm-manager
