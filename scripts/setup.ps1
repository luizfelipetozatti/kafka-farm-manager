[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$ProjectRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$RuntimeRoot = Join-Path $ProjectRoot '.runtime'
$DownloadsDir = Join-Path $RuntimeRoot 'downloads'

$KafkaVersion = '4.4.0'
$KafkaArchiveName = 'kafka_2.13-4.4.0.tgz'
$KafkaHome = Join-Path $RuntimeRoot 'kafka_2.13-4.4.0'
$KafkaUrl = "https://downloads.apache.org/kafka/$KafkaVersion/$KafkaArchiveName"

$KafbatVersion = '1.4.2'
$KafbatDir = Join-Path $RuntimeRoot 'kafka-ui'
$KafbatJar = Join-Path $KafbatDir 'api-v1.4.2.jar'
$KafbatUrl = 'https://github.com/kafbat/kafka-ui/releases/download/v1.4.2/api-v1.4.2.jar'
$KafbatSha256 = '49033ee178312abe89caa09bdeea80d8de6596489e32f56a138cea12ae1aa86f'

$MavenVersion = '3.10.2'
$MavenArchiveName = "apache-maven-$MavenVersion-bin.tar.gz"
$MavenHome = Join-Path $RuntimeRoot "maven\apache-maven-$MavenVersion"
$MavenUrl = "https://dlcdn.apache.org/maven/maven-3/$MavenVersion/binaries/$MavenArchiveName"

function Write-Step {
    param([string]$Message)
    Write-Host ''
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Get-RemoteSha512 {
    param([string]$Uri)

    $response = Invoke-WebRequest -Uri $Uri -UseBasicParsing
    $normalized = [regex]::Replace([string]$response.Content, '\s', '')
    $match = [regex]::Match($normalized, '(?i)[0-9a-f]{128}')

    if (-not $match.Success) {
        throw "Nao foi possivel ler o SHA-512 publicado em: $Uri"
    }

    return $match.Value.ToUpperInvariant()
}

function Get-FileChecksum {
    param(
        [string]$Path,
        [ValidateSet('SHA256', 'SHA512')][string]$Algorithm
    )

    # Usa .NET diretamente para funcionar também em versões do Windows PowerShell
    # que ainda não possuem o cmdlet Get-FileHash.
    switch ($Algorithm) {
        'SHA256' { $hasher = [System.Security.Cryptography.SHA256]::Create() }
        'SHA512' { $hasher = [System.Security.Cryptography.SHA512]::Create() }
    }

    $stream = $null
    try {
        $stream = [System.IO.File]::OpenRead($Path)
        $hashBytes = $hasher.ComputeHash($stream)
        return ([System.BitConverter]::ToString($hashBytes)).Replace('-', '').ToUpperInvariant()
    }
    finally {
        if ($null -ne $stream) { $stream.Dispose() }
        if ($null -ne $hasher) { $hasher.Dispose() }
    }
}

function Download-VerifiedFile {
    param(
        [string]$Uri,
        [string]$Destination,
        [ValidateSet('SHA256', 'SHA512')][string]$Algorithm,
        [string]$ExpectedHash
    )

    if (Test-Path -LiteralPath $Destination) {
        $currentHash = Get-FileChecksum -Path $Destination -Algorithm $Algorithm
        if ($currentHash -eq $ExpectedHash) {
            Write-Host "Arquivo ja baixado e validado: $([System.IO.Path]::GetFileName($Destination))"
            return
        }

        Write-Host "Arquivo existente com checksum diferente. Sera baixado novamente." -ForegroundColor Yellow
        Remove-Item -LiteralPath $Destination -Force
    }

    Write-Host "Baixando $([System.IO.Path]::GetFileName($Destination)) ..."
    Invoke-WebRequest -Uri $Uri -OutFile $Destination -UseBasicParsing

    $actualHash = Get-FileChecksum -Path $Destination -Algorithm $Algorithm
    if ($actualHash -ne $ExpectedHash) {
        Remove-Item -LiteralPath $Destination -Force -ErrorAction SilentlyContinue
        throw "Falha na validacao $Algorithm de $Destination. Download removido."
    }

    Write-Host "Checksum $Algorithm validado." -ForegroundColor Green
}

function Invoke-NativeCommandCapture {
    param(
        [string]$FilePath,
        [string[]]$Arguments
    )

    # java -version escreve sua saída informativa em stderr, mesmo quando retorna sucesso.
    # Windows PowerShell pode transformar essa saída em NativeCommandError.
    # Para apenas estes comandos de diagnóstico, capturamos stderr sem interromper o setup.
    $previousPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $outputLines = @(& $FilePath @Arguments 2>&1 | ForEach-Object { $_.ToString() })
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousPreference
    }

    return [pscustomobject]@{
        Output   = ($outputLines -join [Environment]::NewLine)
        ExitCode = $exitCode
    }
}

function Assert-Jdk21 {
    Write-Step 'Verificando JDK 21'

    $javaCommand = Get-Command 'java.exe' -ErrorAction SilentlyContinue
    if ($null -eq $javaCommand) {
        throw 'JDK 21 nao encontrado no PATH. Instale o Eclipse Temurin JDK 21 e abra um novo CMD. https://adoptium.net/temurin/releases/?version=21'
    }

    $versionResult = Invoke-NativeCommandCapture -FilePath $javaCommand.Source -Arguments @('-version')
    $versionOutput = $versionResult.Output
    if ($versionResult.ExitCode -ne 0) {
        throw "Falha ao executar java -version: $versionOutput"
    }

    if ($versionOutput -notmatch 'version\s+"(?<major>\d+)') {
        throw "Nao foi possivel identificar a versao do Java. Saida: $versionOutput"
    }

    if ([int]$Matches['major'] -ne 21) {
        throw "Este projeto requer JDK 21. Java encontrado: $versionOutput"
    }

    $settingsResult = Invoke-NativeCommandCapture -FilePath $javaCommand.Source -Arguments @('-XshowSettings:properties', '-version')
    $settingsOutput = $settingsResult.Output
    if ($settingsResult.ExitCode -ne 0) {
        throw "Nao foi possivel consultar as propriedades do Java: $settingsOutput"
    }

    $homeMatch = [regex]::Match($settingsOutput, 'java\.home\s*=\s*(.+)')
    if (-not $homeMatch.Success) {
        throw "Nao foi possivel identificar java.home. Saida: $settingsOutput"
    }

    $javaHome = $homeMatch.Groups[1].Value.Trim()
    $javacPath = Join-Path $javaHome 'bin\javac.exe'
    if (-not (Test-Path -LiteralPath $javacPath)) {
        throw "Foi encontrado um runtime Java, mas nao um JDK completo. javac.exe nao existe em $javacPath"
    }

    $env:JAVA_HOME = $javaHome
    $env:PATH = "$(Join-Path $javaHome 'bin');$env:PATH"
    Write-Host "JDK 21 validado: $javaHome" -ForegroundColor Green
}

try {
    Write-Host 'Kafka Farm Manager - preparacao do ambiente local' -ForegroundColor White
    Assert-Jdk21

    if (-not (Get-Command 'tar.exe' -ErrorAction SilentlyContinue)) {
        throw 'tar.exe nao foi encontrado. Atualize o Windows ou disponibilize o utilitario tar.exe no PATH.'
    }

    New-Item -ItemType Directory -Path $DownloadsDir -Force | Out-Null

    Write-Step "Preparando Apache Kafka $KafkaVersion"
    if (-not (Test-Path -LiteralPath (Join-Path $KafkaHome 'libs'))) {
        $kafkaArchive = Join-Path $DownloadsDir $KafkaArchiveName
        $kafkaSha512 = Get-RemoteSha512 "${KafkaUrl}.sha512"
        Download-VerifiedFile -Uri $KafkaUrl -Destination $kafkaArchive -Algorithm SHA512 -ExpectedHash $kafkaSha512

        if (Test-Path -LiteralPath $KafkaHome) {
            Remove-Item -LiteralPath $KafkaHome -Recurse -Force
        }

        & tar.exe -xzf $kafkaArchive -C $RuntimeRoot
        if ($LASTEXITCODE -ne 0) {
            throw "Falha ao extrair o Kafka. Codigo do tar: $LASTEXITCODE"
        }
        Remove-Item -LiteralPath $kafkaArchive -Force -ErrorAction SilentlyContinue
    }

    if (-not (Test-Path -LiteralPath (Join-Path $KafkaHome 'libs')) -or
        -not (Test-Path -LiteralPath (Join-Path $KafkaHome 'config\server.properties'))) {
        throw "Distribuicao Kafka incompleta em $KafkaHome"
    }

    Write-Step "Preparando Kafbat UI $KafbatVersion"
    New-Item -ItemType Directory -Path $KafbatDir -Force | Out-Null
    Download-VerifiedFile -Uri $KafbatUrl -Destination $KafbatJar -Algorithm SHA256 -ExpectedHash $KafbatSha256

    # Os hosts dos clusters remotos sao informacoes internas e nao devem ser gravados no repositorio publico.
    # Guardamos somente esses enderecos em um arquivo local dentro de .runtime (ignorado pelo Git).
    $localClustersFile = Join-Path $KafbatDir 'clusters.local.properties'
    $clusterSettings = @{}
    if (Test-Path -LiteralPath $localClustersFile) {
        foreach ($line in Get-Content -LiteralPath $localClustersFile) {
            $propertyMatch = [regex]::Match($line, '^\s*(?<name>DEV_EVENTS_BOOTSTRAP_SERVERS|UAT_EVENTS_BOOTSTRAP_SERVERS)\s*=\s*(?<value>.*?)\s*$')
            if ($propertyMatch.Success) {
                $clusterSettings[$propertyMatch.Groups['name'].Value] = $propertyMatch.Groups['value'].Value
            }
        }
    }

    function Test-BootstrapServers {
        param([string]$Value)

        if ([string]::IsNullOrWhiteSpace($Value)) { return $false }

        foreach ($server in $Value.Split(',')) {
            $candidate = $server.Trim()
            if ($candidate -notmatch '^(?<host>[A-Za-z0-9][A-Za-z0-9.-]*):(?<port>\d{1,5})$') {
                return $false
            }
            $portNumber = [int]$Matches['port']
            if ($portNumber -lt 1 -or $portNumber -gt 65535) {
                return $false
            }
        }

        return $true
    }

    $devBootstrap = ''
    if ($clusterSettings.ContainsKey('DEV_EVENTS_BOOTSTRAP_SERVERS')) {
        $devBootstrap = [string]$clusterSettings['DEV_EVENTS_BOOTSTRAP_SERVERS']
    }
    if (-not (Test-BootstrapServers -Value $devBootstrap)) {
        Write-Host ''
        Write-Host 'Informe o bootstrap server do cluster DEV (host:porta).' -ForegroundColor Yellow
        $devBootstrap = (Read-Host 'dev-events-broker').Trim()
        if (-not (Test-BootstrapServers -Value $devBootstrap)) {
            throw 'Bootstrap server DEV invalido. Informe host:porta, por exemplo broker.dev.interno:9092.'
        }
    }

    $uatBootstrap = ''
    if ($clusterSettings.ContainsKey('UAT_EVENTS_BOOTSTRAP_SERVERS')) {
        $uatBootstrap = [string]$clusterSettings['UAT_EVENTS_BOOTSTRAP_SERVERS']
    }
    if (-not (Test-BootstrapServers -Value $uatBootstrap)) {
        Write-Host ''
        Write-Host 'Informe o bootstrap server do cluster UAT (host:porta).' -ForegroundColor Yellow
        $uatBootstrap = (Read-Host 'uat-events-broker').Trim()
        if (-not (Test-BootstrapServers -Value $uatBootstrap)) {
            throw 'Bootstrap server UAT invalido. Informe host:porta, por exemplo broker.uat.interno:9092.'
        }
    }

    $localClusterSettingsContent = @"
# Arquivo local; nao versionar.
# Enderecos internos dos clusters Kafka remotos.
DEV_EVENTS_BOOTSTRAP_SERVERS=$devBootstrap
UAT_EVENTS_BOOTSTRAP_SERVERS=$uatBootstrap
"@
    [System.IO.File]::WriteAllText($localClustersFile, $localClusterSettingsContent, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))

    $uiConfig = Join-Path $KafbatDir 'application-local.yml'
    $uiConfigContent = @"
server:
  address: 127.0.0.1
  port: 8080

kafka:
  clusters:
    - name: local
      bootstrapServers: "127.0.0.1:19092"
    - name: dev-events-broker
      bootstrapServers: "$devBootstrap"
    - name: uat-events-broker
      bootstrapServers: "$uatBootstrap"

dynamic.config.enabled: true

auth:
  type: DISABLED
"@
    [System.IO.File]::WriteAllText($uiConfig, $uiConfigContent, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))
    Write-Host 'Configuracao local do Kafbat UI gerada com os clusters local, dev-events-broker e uat-events-broker.' -ForegroundColor Green
    Write-Host "Enderecos remotos armazenados somente em: $localClustersFile"
    Write-Step 'Configurando Kafka local em modo KRaft'
    $serverProperties = Join-Path $KafkaHome 'config\server.properties'
    $kafkaDataDir = Join-Path $RuntimeRoot 'kafka-data'
    New-Item -ItemType Directory -Path $kafkaDataDir -Force | Out-Null
    $metaProperties = Join-Path $kafkaDataDir 'meta.properties'

    if (-not (Test-Path -LiteralPath $metaProperties)) {
        $existingDataEntries = @(Get-ChildItem -LiteralPath $kafkaDataDir -Force)
        if ($existingDataEntries.Count -gt 0) {
            throw "A pasta de dados $kafkaDataDir nao esta vazia, mas nao contem meta.properties. O instalador nao vai formatar essa pasta automaticamente. Inspecione ou escolha um diretorio de dados vazio."
        }

        $templatePath = Join-Path $ProjectRoot 'config\server.properties.template'
        if (-not (Test-Path -LiteralPath $templatePath)) {
            throw "Template nao encontrado: $templatePath"
        }

        $backupPath = "${serverProperties}.apache-default"
        if (-not (Test-Path -LiteralPath $backupPath)) {
            Copy-Item -LiteralPath $serverProperties -Destination $backupPath
        }

        $logDirValue = [System.IO.Path]::GetFullPath($kafkaDataDir).Replace('\', '/')
        $serverConfig = (Get-Content -LiteralPath $templatePath -Raw).Replace('__KAFKA_LOG_DIR__', $logDirValue)
        [System.IO.File]::WriteAllText($serverProperties, $serverConfig, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))

        # Executa StorageTool diretamente pela JVM. O kafka-storage.bat expande
        # um classpath enorme e pode exceder o limite de linha de comando do Windows.
        $javaCommand = Get-Command 'java.exe' -ErrorAction Stop
        $kafkaClasspath = Join-Path $KafkaHome 'libs\*'
        $storageMainClass = 'kafka.tools.StorageTool'

        Write-Host 'Gerando UUID do cluster KRaft...'
        $uuidArgs = @('-cp', $kafkaClasspath, $storageMainClass, 'random-uuid')
        $uuidResult = Invoke-NativeCommandCapture -FilePath $javaCommand.Source -Arguments $uuidArgs
        if ($uuidResult.ExitCode -ne 0) {
            throw "Falha ao gerar UUID KRaft: $($uuidResult.Output)"
        }

        $uuidMatch = [regex]::Match($uuidResult.Output, '(?m)^\s*([A-Za-z0-9_-]{22})\s*$')
        if (-not $uuidMatch.Success) {
            throw "Nao foi possivel interpretar o UUID retornado pelo Kafka: $($uuidResult.Output)"
        }
        $clusterId = $uuidMatch.Groups[1].Value

        Write-Host 'Formatando o diretorio de dados KRaft (primeira execucao)...'
        $formatArgs = @(
            '-cp', $kafkaClasspath,
            $storageMainClass,
            'format', '--standalone',
            '-t', $clusterId,
            '-c', $serverProperties
        )
        $formatResult = Invoke-NativeCommandCapture -FilePath $javaCommand.Source -Arguments $formatArgs
        if ($formatResult.ExitCode -ne 0) {
            throw "Falha ao formatar o Kafka: $($formatResult.Output)"
        }
        if (-not [string]::IsNullOrWhiteSpace($formatResult.Output)) {
            Write-Host $formatResult.Output
        }

        if (-not (Test-Path -LiteralPath $metaProperties)) {
            throw "O Kafka terminou a formatacao, mas meta.properties nao foi encontrado em $kafkaDataDir"
        }

        [System.IO.File]::WriteAllText((Join-Path $RuntimeRoot 'kafka-cluster-id.txt'), $clusterId, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))
        Write-Host 'Kafka KRaft configurado e formatado.' -ForegroundColor Green
    } else {
        Write-Host 'Diretorio KRaft ja formatado. Configuracao e dados existentes foram preservados.'
    }

    Write-Step 'Preparando application.yml'
    $applicationConfig = Join-Path $ProjectRoot 'application.yml'
    $applicationExample = Join-Path $ProjectRoot 'application.yml.example'
    if (-not (Test-Path -LiteralPath $applicationConfig)) {
        Copy-Item -LiteralPath $applicationExample -Destination $applicationConfig
        Write-Host 'application.yml criado a partir do exemplo.'
    } else {
        Write-Host 'application.yml existente preservado; nenhum valor local foi sobrescrito.'
    }

    Write-Step "Preparando Apache Maven $MavenVersion"
    if (-not (Test-Path -LiteralPath (Join-Path $MavenHome 'bin\mvn.cmd'))) {
        $mavenArchive = Join-Path $DownloadsDir $MavenArchiveName
        $mavenSha512 = Get-RemoteSha512 "${MavenUrl}.sha512"
        Download-VerifiedFile -Uri $MavenUrl -Destination $mavenArchive -Algorithm SHA512 -ExpectedHash $mavenSha512

        $mavenParent = Join-Path $RuntimeRoot 'maven'
        New-Item -ItemType Directory -Path $mavenParent -Force | Out-Null
        & tar.exe -xzf $mavenArchive -C $mavenParent
        if ($LASTEXITCODE -ne 0) {
            throw "Falha ao extrair o Maven. Codigo do tar: $LASTEXITCODE"
        }
        Remove-Item -LiteralPath $mavenArchive -Force -ErrorAction SilentlyContinue
        $MavenHome = Join-Path $mavenParent "apache-maven-$MavenVersion"
    }

    $mavenCommand = Join-Path $MavenHome 'bin\mvn.cmd'
    if (-not (Test-Path -LiteralPath $mavenCommand)) {
        throw "Maven nao encontrado depois da extracao: $mavenCommand"
    }

    Write-Step 'Compilando o projeto e executando os testes'
    Push-Location $ProjectRoot
    try {
        & $mavenCommand clean test package
        if ($LASTEXITCODE -ne 0) {
            throw "Build Maven falhou com codigo $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }

    Write-Host ''
    Write-Host 'PREPARACAO CONCLUIDA' -ForegroundColor Green
    Write-Host "Kafka: $KafkaHome"
    Write-Host "Kafbat UI: $KafbatJar"
    Write-Host "Maven: $MavenHome"
    Write-Host "Configuracao: $applicationConfig"
    Write-Host "Fat JAR: $(Join-Path $ProjectRoot 'target\kafka-farm-manager-1.0.0.jar')"
    Write-Host ''
    Write-Host 'Revise application.yml e depois execute:'
    Write-Host 'java -jar target\kafka-farm-manager-1.0.0.jar status'
    Write-Host 'java -jar target\kafka-farm-manager-1.0.0.jar start'
    exit 0
}
catch {
    Write-Host ''
    Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Nenhuma verificacao SSL foi desativada. Se o download foi bloqueado pelo proxy, solicite liberacao dos dominios oficiais ou orientacao da TI.' -ForegroundColor Yellow
    exit 1
}
) {
                $clusterSettings[$matches[1]] = $matches[2]
            }
        }
    }

    function Test-BootstrapServers {
        param([string]$Value)

        if ([string]::IsNullOrWhiteSpace($Value)) { return $false }

        foreach ($server in $Value.Split(',')) {
            $candidate = $server.Trim()
            if ($candidate -notmatch '^(?<host>[A-Za-z0-9][A-Za-z0-9.-]*):(?<port>\d{1,5})

    Write-Step 'Configurando Kafka local em modo KRaft'
    $serverProperties = Join-Path $KafkaHome 'config\server.properties'
    $kafkaDataDir = Join-Path $RuntimeRoot 'kafka-data'
    New-Item -ItemType Directory -Path $kafkaDataDir -Force | Out-Null
    $metaProperties = Join-Path $kafkaDataDir 'meta.properties'

    if (-not (Test-Path -LiteralPath $metaProperties)) {
        $existingDataEntries = @(Get-ChildItem -LiteralPath $kafkaDataDir -Force)
        if ($existingDataEntries.Count -gt 0) {
            throw "A pasta de dados $kafkaDataDir nao esta vazia, mas nao contem meta.properties. O instalador nao vai formatar essa pasta automaticamente. Inspecione ou escolha um diretorio de dados vazio."
        }

        $templatePath = Join-Path $ProjectRoot 'config\server.properties.template'
        if (-not (Test-Path -LiteralPath $templatePath)) {
            throw "Template nao encontrado: $templatePath"
        }

        $backupPath = "${serverProperties}.apache-default"
        if (-not (Test-Path -LiteralPath $backupPath)) {
            Copy-Item -LiteralPath $serverProperties -Destination $backupPath
        }

        $logDirValue = [System.IO.Path]::GetFullPath($kafkaDataDir).Replace('\', '/')
        $serverConfig = (Get-Content -LiteralPath $templatePath -Raw).Replace('__KAFKA_LOG_DIR__', $logDirValue)
        [System.IO.File]::WriteAllText($serverProperties, $serverConfig, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))

        # Executa StorageTool diretamente pela JVM. O kafka-storage.bat expande
        # um classpath enorme e pode exceder o limite de linha de comando do Windows.
        $javaCommand = Get-Command 'java.exe' -ErrorAction Stop
        $kafkaClasspath = Join-Path $KafkaHome 'libs\*'
        $storageMainClass = 'kafka.tools.StorageTool'

        Write-Host 'Gerando UUID do cluster KRaft...'
        $uuidArgs = @('-cp', $kafkaClasspath, $storageMainClass, 'random-uuid')
        $uuidResult = Invoke-NativeCommandCapture -FilePath $javaCommand.Source -Arguments $uuidArgs
        if ($uuidResult.ExitCode -ne 0) {
            throw "Falha ao gerar UUID KRaft: $($uuidResult.Output)"
        }

        $uuidMatch = [regex]::Match($uuidResult.Output, '(?m)^\s*([A-Za-z0-9_-]{22})\s*$')
        if (-not $uuidMatch.Success) {
            throw "Nao foi possivel interpretar o UUID retornado pelo Kafka: $($uuidResult.Output)"
        }
        $clusterId = $uuidMatch.Groups[1].Value

        Write-Host 'Formatando o diretorio de dados KRaft (primeira execucao)...'
        $formatArgs = @(
            '-cp', $kafkaClasspath,
            $storageMainClass,
            'format', '--standalone',
            '-t', $clusterId,
            '-c', $serverProperties
        )
        $formatResult = Invoke-NativeCommandCapture -FilePath $javaCommand.Source -Arguments $formatArgs
        if ($formatResult.ExitCode -ne 0) {
            throw "Falha ao formatar o Kafka: $($formatResult.Output)"
        }
        if (-not [string]::IsNullOrWhiteSpace($formatResult.Output)) {
            Write-Host $formatResult.Output
        }

        if (-not (Test-Path -LiteralPath $metaProperties)) {
            throw "O Kafka terminou a formatacao, mas meta.properties nao foi encontrado em $kafkaDataDir"
        }

        [System.IO.File]::WriteAllText((Join-Path $RuntimeRoot 'kafka-cluster-id.txt'), $clusterId, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))
        Write-Host 'Kafka KRaft configurado e formatado.' -ForegroundColor Green
    } else {
        Write-Host 'Diretorio KRaft ja formatado. Configuracao e dados existentes foram preservados.'
    }

    Write-Step 'Preparando application.yml'
    $applicationConfig = Join-Path $ProjectRoot 'application.yml'
    $applicationExample = Join-Path $ProjectRoot 'application.yml.example'
    if (-not (Test-Path -LiteralPath $applicationConfig)) {
        Copy-Item -LiteralPath $applicationExample -Destination $applicationConfig
        Write-Host 'application.yml criado a partir do exemplo.'
    } else {
        Write-Host 'application.yml existente preservado; nenhum valor local foi sobrescrito.'
    }

    Write-Step "Preparando Apache Maven $MavenVersion"
    if (-not (Test-Path -LiteralPath (Join-Path $MavenHome 'bin\mvn.cmd'))) {
        $mavenArchive = Join-Path $DownloadsDir $MavenArchiveName
        $mavenSha512 = Get-RemoteSha512 "${MavenUrl}.sha512"
        Download-VerifiedFile -Uri $MavenUrl -Destination $mavenArchive -Algorithm SHA512 -ExpectedHash $mavenSha512

        $mavenParent = Join-Path $RuntimeRoot 'maven'
        New-Item -ItemType Directory -Path $mavenParent -Force | Out-Null
        & tar.exe -xzf $mavenArchive -C $mavenParent
        if ($LASTEXITCODE -ne 0) {
            throw "Falha ao extrair o Maven. Codigo do tar: $LASTEXITCODE"
        }
        Remove-Item -LiteralPath $mavenArchive -Force -ErrorAction SilentlyContinue
        $MavenHome = Join-Path $mavenParent "apache-maven-$MavenVersion"
    }

    $mavenCommand = Join-Path $MavenHome 'bin\mvn.cmd'
    if (-not (Test-Path -LiteralPath $mavenCommand)) {
        throw "Maven nao encontrado depois da extracao: $mavenCommand"
    }

    Write-Step 'Compilando o projeto e executando os testes'
    Push-Location $ProjectRoot
    try {
        & $mavenCommand clean test package
        if ($LASTEXITCODE -ne 0) {
            throw "Build Maven falhou com codigo $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }

    Write-Host ''
    Write-Host 'PREPARACAO CONCLUIDA' -ForegroundColor Green
    Write-Host "Kafka: $KafkaHome"
    Write-Host "Kafbat UI: $KafbatJar"
    Write-Host "Maven: $MavenHome"
    Write-Host "Configuracao: $applicationConfig"
    Write-Host "Fat JAR: $(Join-Path $ProjectRoot 'target\kafka-farm-manager-1.0.0.jar')"
    Write-Host ''
    Write-Host 'Revise application.yml e depois execute:'
    Write-Host 'java -jar target\kafka-farm-manager-1.0.0.jar status'
    Write-Host 'java -jar target\kafka-farm-manager-1.0.0.jar start'
    exit 0
}
catch {
    Write-Host ''
    Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Nenhuma verificacao SSL foi desativada. Se o download foi bloqueado pelo proxy, solicite liberacao dos dominios oficiais ou orientacao da TI.' -ForegroundColor Yellow
    exit 1
}
) {
                return $false
            }
            $portNumber = [int]$Matches['port']
            if ($portNumber -lt 1 -or $portNumber -gt 65535) {
                return $false
            }
        }

        return $true
    }

    $devBootstrap = [string]$clusterSettings['DEV_EVENTS_BOOTSTRAP_SERVERS']
    if (-not (Test-BootstrapServers -Value $devBootstrap)) {
        Write-Host ''
        Write-Host 'Informe o bootstrap server do cluster DEV (host:porta).' -ForegroundColor Yellow
        $devBootstrap = (Read-Host 'dev-events-broker').Trim()
        if (-not (Test-BootstrapServers -Value $devBootstrap)) {
            throw 'Bootstrap server DEV invalido. Informe host:porta, por exemplo broker.dev.interno:9092.'
        }
    }

    $uatBootstrap = [string]$clusterSettings['UAT_EVENTS_BOOTSTRAP_SERVERS']
    if (-not (Test-BootstrapServers -Value $uatBootstrap)) {
        Write-Host ''
        Write-Host 'Informe o bootstrap server do cluster UAT (host:porta).' -ForegroundColor Yellow
        $uatBootstrap = (Read-Host 'uat-events-broker').Trim()
        if (-not (Test-BootstrapServers -Value $uatBootstrap)) {
            throw 'Bootstrap server UAT invalido. Informe host:porta, por exemplo broker.uat.interno:9092.'
        }
    }

    $localClusterSettingsContent = @"
# Arquivo local; nao versionar.
# Enderecos internos dos clusters Kafka remotos.
DEV_EVENTS_BOOTSTRAP_SERVERS=$devBootstrap
UAT_EVENTS_BOOTSTRAP_SERVERS=$uatBootstrap
"@
    [System.IO.File]::WriteAllText($localClustersFile, $localClusterSettingsContent, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))

    $uiConfig = Join-Path $KafbatDir 'application-local.yml'
    $uiConfigContent = @"
server:
  address: 127.0.0.1
  port: 8080

kafka:
  clusters:
    - name: local
      bootstrapServers: "127.0.0.1:19092"
    - name: dev-events-broker
      bootstrapServers: "$devBootstrap"
    - name: uat-events-broker
      bootstrapServers: "$uatBootstrap"

dynamic.config.enabled: true

auth:
  type: DISABLED
"@
    [System.IO.File]::WriteAllText($uiConfig, $uiConfigContent, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))
    Write-Host 'Configuracao local do Kafbat UI gerada com os clusters local, dev-events-broker e uat-events-broker.' -ForegroundColor Green
    Write-Host "Enderecos remotos armazenados somente em: $localClustersFile"

    Write-Step 'Configurando Kafka local em modo KRaft'
    $serverProperties = Join-Path $KafkaHome 'config\server.properties'
    $kafkaDataDir = Join-Path $RuntimeRoot 'kafka-data'
    New-Item -ItemType Directory -Path $kafkaDataDir -Force | Out-Null
    $metaProperties = Join-Path $kafkaDataDir 'meta.properties'

    if (-not (Test-Path -LiteralPath $metaProperties)) {
        $existingDataEntries = @(Get-ChildItem -LiteralPath $kafkaDataDir -Force)
        if ($existingDataEntries.Count -gt 0) {
            throw "A pasta de dados $kafkaDataDir nao esta vazia, mas nao contem meta.properties. O instalador nao vai formatar essa pasta automaticamente. Inspecione ou escolha um diretorio de dados vazio."
        }

        $templatePath = Join-Path $ProjectRoot 'config\server.properties.template'
        if (-not (Test-Path -LiteralPath $templatePath)) {
            throw "Template nao encontrado: $templatePath"
        }

        $backupPath = "${serverProperties}.apache-default"
        if (-not (Test-Path -LiteralPath $backupPath)) {
            Copy-Item -LiteralPath $serverProperties -Destination $backupPath
        }

        $logDirValue = [System.IO.Path]::GetFullPath($kafkaDataDir).Replace('\', '/')
        $serverConfig = (Get-Content -LiteralPath $templatePath -Raw).Replace('__KAFKA_LOG_DIR__', $logDirValue)
        [System.IO.File]::WriteAllText($serverProperties, $serverConfig, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))

        # Executa StorageTool diretamente pela JVM. O kafka-storage.bat expande
        # um classpath enorme e pode exceder o limite de linha de comando do Windows.
        $javaCommand = Get-Command 'java.exe' -ErrorAction Stop
        $kafkaClasspath = Join-Path $KafkaHome 'libs\*'
        $storageMainClass = 'kafka.tools.StorageTool'

        Write-Host 'Gerando UUID do cluster KRaft...'
        $uuidArgs = @('-cp', $kafkaClasspath, $storageMainClass, 'random-uuid')
        $uuidResult = Invoke-NativeCommandCapture -FilePath $javaCommand.Source -Arguments $uuidArgs
        if ($uuidResult.ExitCode -ne 0) {
            throw "Falha ao gerar UUID KRaft: $($uuidResult.Output)"
        }

        $uuidMatch = [regex]::Match($uuidResult.Output, '(?m)^\s*([A-Za-z0-9_-]{22})\s*$')
        if (-not $uuidMatch.Success) {
            throw "Nao foi possivel interpretar o UUID retornado pelo Kafka: $($uuidResult.Output)"
        }
        $clusterId = $uuidMatch.Groups[1].Value

        Write-Host 'Formatando o diretorio de dados KRaft (primeira execucao)...'
        $formatArgs = @(
            '-cp', $kafkaClasspath,
            $storageMainClass,
            'format', '--standalone',
            '-t', $clusterId,
            '-c', $serverProperties
        )
        $formatResult = Invoke-NativeCommandCapture -FilePath $javaCommand.Source -Arguments $formatArgs
        if ($formatResult.ExitCode -ne 0) {
            throw "Falha ao formatar o Kafka: $($formatResult.Output)"
        }
        if (-not [string]::IsNullOrWhiteSpace($formatResult.Output)) {
            Write-Host $formatResult.Output
        }

        if (-not (Test-Path -LiteralPath $metaProperties)) {
            throw "O Kafka terminou a formatacao, mas meta.properties nao foi encontrado em $kafkaDataDir"
        }

        [System.IO.File]::WriteAllText((Join-Path $RuntimeRoot 'kafka-cluster-id.txt'), $clusterId, (New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false))
        Write-Host 'Kafka KRaft configurado e formatado.' -ForegroundColor Green
    } else {
        Write-Host 'Diretorio KRaft ja formatado. Configuracao e dados existentes foram preservados.'
    }

    Write-Step 'Preparando application.yml'
    $applicationConfig = Join-Path $ProjectRoot 'application.yml'
    $applicationExample = Join-Path $ProjectRoot 'application.yml.example'
    if (-not (Test-Path -LiteralPath $applicationConfig)) {
        Copy-Item -LiteralPath $applicationExample -Destination $applicationConfig
        Write-Host 'application.yml criado a partir do exemplo.'
    } else {
        Write-Host 'application.yml existente preservado; nenhum valor local foi sobrescrito.'
    }

    Write-Step "Preparando Apache Maven $MavenVersion"
    if (-not (Test-Path -LiteralPath (Join-Path $MavenHome 'bin\mvn.cmd'))) {
        $mavenArchive = Join-Path $DownloadsDir $MavenArchiveName
        $mavenSha512 = Get-RemoteSha512 "${MavenUrl}.sha512"
        Download-VerifiedFile -Uri $MavenUrl -Destination $mavenArchive -Algorithm SHA512 -ExpectedHash $mavenSha512

        $mavenParent = Join-Path $RuntimeRoot 'maven'
        New-Item -ItemType Directory -Path $mavenParent -Force | Out-Null
        & tar.exe -xzf $mavenArchive -C $mavenParent
        if ($LASTEXITCODE -ne 0) {
            throw "Falha ao extrair o Maven. Codigo do tar: $LASTEXITCODE"
        }
        Remove-Item -LiteralPath $mavenArchive -Force -ErrorAction SilentlyContinue
        $MavenHome = Join-Path $mavenParent "apache-maven-$MavenVersion"
    }

    $mavenCommand = Join-Path $MavenHome 'bin\mvn.cmd'
    if (-not (Test-Path -LiteralPath $mavenCommand)) {
        throw "Maven nao encontrado depois da extracao: $mavenCommand"
    }

    Write-Step 'Compilando o projeto e executando os testes'
    Push-Location $ProjectRoot
    try {
        & $mavenCommand clean test package
        if ($LASTEXITCODE -ne 0) {
            throw "Build Maven falhou com codigo $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }

    Write-Host ''
    Write-Host 'PREPARACAO CONCLUIDA' -ForegroundColor Green
    Write-Host "Kafka: $KafkaHome"
    Write-Host "Kafbat UI: $KafbatJar"
    Write-Host "Maven: $MavenHome"
    Write-Host "Configuracao: $applicationConfig"
    Write-Host "Fat JAR: $(Join-Path $ProjectRoot 'target\kafka-farm-manager-1.0.0.jar')"
    Write-Host ''
    Write-Host 'Revise application.yml e depois execute:'
    Write-Host 'java -jar target\kafka-farm-manager-1.0.0.jar status'
    Write-Host 'java -jar target\kafka-farm-manager-1.0.0.jar start'
    exit 0
}
catch {
    Write-Host ''
    Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Nenhuma verificacao SSL foi desativada. Se o download foi bloqueado pelo proxy, solicite liberacao dos dominios oficiais ou orientacao da TI.' -ForegroundColor Yellow
    exit 1
}
