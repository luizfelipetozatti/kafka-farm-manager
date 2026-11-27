# kafka-farm-manager

CLI Java 21 para iniciar/parar Kafka local, verificar status, criar tópicos e iniciar Kafbat UI. Não usa Docker, WSL ou PowerShell.

## Requisitos
- Windows e JDK 21.
- Apache Kafka 4.4.0 extraído em pasta com `libs/` e `config/server.properties`.
- JAR Kafbat UI compatível com Java 21 (opcional).
- Maven 3.9+ somente para build.

## Build
Na máquina de desenvolvimento:
```cmd
mvn clean test package
```
Artefato: `target\kafka-farm-manager-1.0.0.jar`. Copie o JAR, `application.yml.example` e `kafka-topics.yml` para uma pasta de trabalho na farm. Renomeie `application.yml.example` para `application.yml` e ajuste os caminhos locais.

## Configuração
Edite `application.yml`. `kafka.home` aponta para a raiz do Kafka (por exemplo, `C:/dev/kafka`). `ui.jar` aponta para o JAR Kafbat UI. Caminhos relativos são resolvidos a partir da pasta do YAML.
O `application-local.yml` do Kafbat UI deve ficar ao lado do JAR e conter `bootstrapServers: "127.0.0.1:19092"`.

## Comandos (CMD)
```cmd
java -jar kafka-farm-manager-1.0.0.jar start
java -jar kafka-farm-manager-1.0.0.jar status
java -jar kafka-farm-manager-1.0.0.jar topics
java -jar kafka-farm-manager-1.0.0.jar stop
```
Ou:
```cmd
java -jar kafka-farm-manager-1.0.0.jar start --config application.yml
```

## Implementação
O gerenciador inicia o broker diretamente pela classe `kafka.Kafka` com classpath `<kafka.home>/libs/*`, evitando `kafka-server-start.bat` e a dependência de WMIC. O PID é salvo em `<kafka.home>/manager/`. Logs ficam em `<kafka.home>/logs/`.
Tópicos são criados via Kafka AdminClient apenas quando ausentes. Kafbat UI é iniciado como processo Java separado.

## Cuidados
- Use somente com seu broker local, nunca aponte para clusters compartilhados.
- `stop` encerra os processos filhos registrados. Tenta encerramento normal e força após 15 segundos. Teste primeiro.
- PID files podem ficar obsoletos após encerramento abrupto.
- O gerenciador não baixa binários nem altera ExecutionPolicy.
- Políticas corporativas podem impedir processos Java filhos; valide com infraestrutura.
