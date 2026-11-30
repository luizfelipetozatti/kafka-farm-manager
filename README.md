# Kafka Farm Manager

Gerenciador de um ambiente **Kafka local para Windows**, com inicialização e parada do broker e do Kafbat UI. Cada desenvolvedor mantém sua própria instalação e seus próprios dados, sem depender de pods ou clusters compartilhados.

## Comece por aqui

Depois de instalar o **Git** e o **JDK 21**, o processo é simples:

1. Clone este repositório.
2. Entre na pasta do projeto.
3. Execute **`setup.cmd`**.
4. Quando a preparação terminar, use os comandos `start`, `status` e `stop`.

Você **não precisa baixar Kafka, Kafbat UI ou Maven manualmente**, nem editar o `server.properties` na instalação padrão. O instalador prepara esses componentes e configura o ambiente local automaticamente. Na primeira execução, ele também solicita os dois endereços bootstrap internos (DEV e UAT) para cadastrar os clusters remotos no Kafbat UI. Esses endereços ficam somente em um arquivo local ignorado pelo Git.

### Pré-requisitos

- Windows 10/11.
- Git for Windows.
- JDK 21 completo, com `java` e `javac` disponíveis no `PATH`.
- PowerShell e `tar.exe` — disponíveis por padrão nas versões atuais do Windows 10/11.
- Acesso HTTPS aos endereços de download e aos repositórios Maven.

> O JDK 21 é o único runtime que precisa estar instalado antes de executar o setup. O Maven, o Kafka e o Kafbat UI são baixados pelo próprio instalador.

## 1. Clonar o projeto

Abra o CMD em uma pasta onde seu usuário tenha permissão de escrita. Exemplo:

```cmd
cd /d %USERPROFILE%
mkdir repos
cd repos
git clone https://github.com/luizfelipetozatti/kafka-farm-manager.git
cd kafka-farm-manager
```

Se a pasta `repos` já existir, apenas entre nela; não é necessário executar `mkdir` novamente.

## 2. Executar o instalador

Na raiz do projeto, execute:

```cmd
setup.cmd
```

**É só isso para preparar o ambiente.** Não execute scripts de instalação do Kafka separadamente e não precisa abrir ou editar os arquivos de configuração antes do setup.

### O que o `setup.cmd` faz

O arquivo `setup.cmd` inicia o instalador PowerShell do projeto. Ele executa as etapas abaixo, em sequência:

| Etapa | O que é feito |
|---|---|
| 1. Java | Confere se existe um JDK 21 completo, incluindo `javac` |
| 2. Kafka | Baixa Apache Kafka 4.4.0, valida o SHA-512 e extrai a distribuição |
| 3. Configuração Kafka | Gera `server.properties` para um broker local KRaft, nas portas 19092 e 19093 |
| 4. Dados KRaft | Gera um UUID e formata o armazenamento local na primeira instalação |
| 5. Kafbat UI | Baixa Kafbat UI 1.4.2, valida o SHA-256, solicita os bootstrap servers DEV/UAT uma vez e configura três clusters: local, dev-events-broker e uat-events-broker |
| 6. Maven | Baixa Apache Maven 3.10.2, valida o SHA-512 e o extrai localmente |
| 7. Configuração do projeto | Cria `application.yml` a partir do exemplo, se ainda não existir |
| 8. Build | Executa os testes e gera o Fat JAR com `clean test package` |

Ao final, procure pelas mensagens:

```text
PREPARACAO CONCLUIDA
BUILD SUCCESS
```

O JAR do gerenciador estará em:

```text
target\kafka-farm-manager-1.0.0.jar
```

### Onde tudo é instalado?

Os binários e dados ficam dentro da pasta do projeto, em `.runtime/`. Essa pasta é ignorada pelo Git e não é enviada ao repositório:

```text
kafka-farm-manager/
├── setup.cmd
├── application.yml
├── application.yml.example
├── kafka-topics.yml
├── target/
│   └── kafka-farm-manager-1.0.0.jar
└── .runtime/
    ├── kafka_2.13-4.4.0/
    │   ├── bin/
    │   ├── config/
    │   │   └── server.properties
    │   ├── libs/
    │   ├── logs/
    │   └── manager/
    ├── kafka-ui/
    │   ├── api-v1.4.2.jar
    │   ├── application-local.yml
    │   └── clusters.local.properties
    ├── kafka-data/
    └── maven/
        └── apache-maven-3.10.2/
```

Cada colega terá sua própria cópia desses binários e seu próprio diretório de dados. O arquivo `.runtime/kafka-ui/clusters.local.properties` guarda os endereços internos informados durante o setup; ele também fica fora do Git. **Não compartilhe nem versione a pasta `.runtime/kafka-data` ou arquivos locais de configuração.**

## 3. Usar o ambiente

Execute os comandos a partir da raiz do repositório.

### Verificar o status

```cmd
java -jar target\kafka-farm-manager-1.0.0.jar status
```

### Iniciar Kafka, tópicos e Kafbat UI

```cmd
java -jar target\kafka-farm-manager-1.0.0.jar start
```

O gerenciador inicia o broker local, aguarda a conexão, cria os tópicos definidos em `kafka-topics.yml` que ainda não existirem e inicia o Kafbat UI.

### Abrir a interface

Depois que o comando `start` terminar, abra:

http://127.0.0.1:8080

A interface é vinculada ao loopback (`127.0.0.1`) e configurada com três clusters: `local`, `dev-events-broker` e `uat-events-broker`. A autenticação da UI está desabilitada para este cenário local. Não exponha essa interface à rede corporativa ou à internet.

### Parar os serviços

```cmd
java -jar target\kafka-farm-manager-1.0.0.jar stop
```

O gerenciador tenta encerrar primeiro o Kafbat UI e depois o Kafka. Ele aguarda até 15 segundos por processo e pode forçar o encerramento se necessário. Não execute `stop` durante um processamento local que precise preservar.

## 4. Configuração padrão

Em um clone novo, o instalador cria automaticamente `application.yml` com os caminhos relativos para a pasta `.runtime`. Normalmente, não há nada para editar.

O exemplo contém:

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

A configuração padrão do Kafka usa:

- Broker PLAINTEXT: `127.0.0.1:19092`.
- Controller KRaft: `127.0.0.1:19093`.
- Um único nó combinado broker/controller.
- Dados locais em `.runtime/kafka-data`.

O `application.yml` é ignorado pelo Git. Se o arquivo já existir, o setup **não o sobrescreve**. Nesse caso, confira se seus caminhos apontam para a pasta `.runtime` do projeto.

Na primeira execução, o setup solicita os bootstrap servers dos clusters `dev-events-broker` e `uat-events-broker` no formato `host:porta`. Depois, grava esses valores em `.runtime/kafka-ui/clusters.local.properties` e gera `.runtime/kafka-ui/application-local.yml` com os três clusters. Nas execuções seguintes, os valores válidos são reutilizados sem perguntar novamente. Para mudar os endereços, edite `clusters.local.properties` e execute `setup.cmd` novamente.

O setup também preserva a configuração original distribuída pelo Apache como `server.properties.apache-default`. Para gerar o UUID do cluster e formatar o armazenamento KRaft, o instalador chama diretamente a classe `kafka.tools.StorageTool` pela JVM, usando o classpath `.runtime/kafka_2.13-4.4.0/libs/*`. Ele evita chamar `kafka-storage.bat`, que pode montar uma linha de comando maior que o limite aceito pelo Windows em algumas máquinas. O diretório de dados só é formatado se ainda não houver `meta.properties` e a pasta estiver vazia. Se houver arquivos sem metadados, o instalador para e pede inspeção, em vez de formatar os dados às cegas.

## 5. Versões utilizadas

| Componente | Versão | Como é obtido |
|---|---:|---|
| Java JDK | 21 | Instalado previamente pelo desenvolvedor |
| Apache Kafka | 4.4.0 (Scala 2.13) | Download automático |
| Kafbat UI | 1.4.2 | Download automático |
| Apache Maven | 3.10.2 | Download e extração local automáticos |

O Kafbat UI fica na versão 1.4.2 porque ela é compatível com Java 21. A versão 1.5.1 passou a utilizar Java 25 no build; não a substitua sem revisar a compatibilidade e a forma de iniciar a UI.

Os binários são obtidos das fontes oficiais:

- [Eclipse Temurin JDK 21](https://adoptium.net/temurin/releases/?version=21)
- [Apache Kafka 4.4.0](https://kafka.apache.org/community/downloads/)
- [Kafbat UI 1.4.2](https://github.com/kafbat/kafka-ui/releases/tag/v1.4.2)
- [Apache Maven 3.10.2](https://maven.apache.org/download.cgi)

## 6. Solução de problemas

**O setup informa que não encontrou Java 21**

Instale o JDK 21 completo, adicione a pasta `bin` ao `PATH`, abra um novo CMD e confira:

```cmd
java -version
javac -version
```

Os dois comandos devem indicar a versão 21.

**O Git apresenta erro de permissão ao clonar**

Clone dentro de uma pasta em que seu usuário tenha permissão de escrita, como `%USERPROFILE%\repos`.

**O Git apresenta erro SSL na rede corporativa**

Quando a CA corporativa já estiver instalada nos certificados confiáveis do Windows, o Git for Windows pode usar o mecanismo de certificados do Windows:

```cmd
git config --global http.sslBackend schannel
```

Não desative a validação SSL. Os checksums SHA-256/SHA-512 são calculados pelas APIs criptográficas do .NET, sem depender do cmdlet `Get-FileHash`, que pode não estar disponível em versões antigas do Windows PowerShell. Se a CA não estiver instalada ou os downloads do setup forem bloqueados, solicite orientação à TI.

**O setup falha durante downloads**

O instalador usa HTTPS e valida os checksums dos arquivos. Verifique o acesso a `downloads.apache.org`, `dlcdn.apache.org`, `github.com` e aos repositórios Maven. Se a rede corporativa bloquear esses endereços, solicite sua liberação à TI.

**O setup informa que a pasta KRaft não pode ser formatada**

Não apague arquivos manualmente antes de entender o que existe na pasta `.runtime/kafka-data`. O instalador interrompe de propósito quando encontra dados sem `meta.properties`.

**Kafka ou Kafbat UI não iniciam**

Confira se as portas 19092, 19093 e 8080 estão livres:

```cmd
netstat -ano | findstr :19092
netstat -ano | findstr :19093
netstat -ano | findstr :8080
```

Consulte os logs em:

```text
.runtime\kafka_2.13-4.4.0\logs\manager-kafka.log
.runtime\kafka_2.13-4.4.0\logs\manager-kafbat-ui.log
```

## 7. Observações técnicas e segurança

### Por que o gerenciador inicia o Kafka diretamente pela JVM?

O gerenciador chama diretamente a classe principal `kafka.Kafka`, usando os JARs da distribuição em `<kafka.home>\libs`. Assim, evita depender dos scripts `.bat` de inicialização do Kafka no Windows.

Na distribuição Apache Kafka 4.4.0, o script oficial `bin\windows\kafka-server-start.bat` consulta a arquitetura do Windows por meio do comando `wmic` para definir parâmetros padrão de memória da JVM. O WMIC pode não estar disponível ou ser restringido em algumas máquinas corporativas. A chamada direta à JVM evita essa dependência e permite ao gerenciador controlar a memória, o PID e os logs do processo.

O broker continua sendo o **Apache Kafka oficial**. A diferença é somente a forma de iniciá-lo.

Referência: [script oficial kafka-server-start.bat do Apache Kafka 4.4.0](https://github.com/apache/kafka/blob/4.4.0/bin/windows/kafka-server-start.bat).

### Cuidados de uso

- Use somente para uma instância Kafka local de desenvolvimento.
- Mantenha os listeners vinculados a `127.0.0.1`; não aponte o gerenciador para clusters de homologação, produção ou pods compartilhados.
- Cada desenvolvedor deve ter seu próprio diretório de dados e UUID KRaft.
- Não compartilhe a pasta `.runtime/kafka-data` entre máquinas.
- A autenticação do Kafbat UI está desabilitada no perfil local; não exponha a interface fora da própria máquina.
- O comando `stop` pode recorrer ao encerramento forçado após 15 segundos.
- Os nomes `dev-events-broker` e `uat-events-broker` são configurados automaticamente, mas os endereços bootstrap permanecem apenas no arquivo local `.runtime/kafka-ui/clusters.local.properties`.
- Endereços bootstrap não são senhas ou tokens, mas podem revelar nomes e topologia da infraestrutura interna. Não os publique em um repositório público. Caso os clusters exijam SASL/SSL ou credenciais adicionais, a configuração de segurança do cliente Kafbat UI também deverá ser adicionada localmente.

---

Projeto: https://github.com/luizfelipetozatti/kafka-farm-manager
