package dev.luiz.kafkafarm;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.dataformat.yaml.YAMLFactory;
import java.nio.file.*;
import java.time.Duration;
import java.util.*;
import java.io.File;
import java.net.*;
import java.net.http.*;
import java.util.concurrent.TimeUnit;

public class Manager {
 private final AppConfig c; private final Path managerDir, kafkaPid, uiPid;
 public Manager(AppConfig c) throws Exception {
  this.c=c; managerDir=c.kafka().home().resolve("manager"); Files.createDirectories(managerDir);
  kafkaPid=managerDir.resolve("kafka.pid"); uiPid=managerDir.resolve("kafbat-ui.pid");
 }
 private String bootstrap(){ return c.kafka().host()+":"+c.kafka().port(); }
 private boolean brokerUp(){ try(KafkaAdminService a=new KafkaAdminService(bootstrap())){return a.available();} }
 public void start() throws Exception {
  if(!brokerUp()){
   Path home=c.kafka().home();
   if(!Files.isDirectory(home.resolve("libs")) || !Files.exists(home.resolve("config/server.properties"))) throw new IllegalStateException("kafka.home deve apontar para a pasta contendo libs e config/server.properties");
   Path java=Path.of(System.getProperty("java.home"),"bin","java.exe");
   // O curinga do classpath é interpretado pelo launcher Java; não pode ser criado como Path no Windows.
   String libsClasspath=home.resolve("libs").toString()+File.separator+"*";
   List<String> args=List.of(java.toString(),"-Xms"+c.kafka().heapMin(),"-Xmx"+c.kafka().heapMax(),"-cp",libsClasspath,"kafka.Kafka",home.resolve("config/server.properties").toString());
   Path kafkaLog=home.resolve("logs/manager-kafka.log");
   Files.createDirectories(kafkaLog.getParent());
   Process p=new ProcessBuilder(args).directory(home.toFile()).redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.appendTo(kafkaLog.toFile())).start();
   Files.writeString(kafkaPid,Long.toString(p.pid()));
   waitBroker(c.kafka().startupTimeoutSeconds());
  } else System.out.println("Kafka já está ativo.");
  createTopics();
  if(c.ui().enabled()) startUi();
 }
 private void waitBroker(int seconds) throws Exception {
  long end=System.nanoTime()+Duration.ofSeconds(seconds).toNanos();
  while(System.nanoTime()<end){ if(brokerUp()){System.out.println("Kafka ONLINE: "+bootstrap());return;}
   long pid=readPid(kafkaPid); if(pid>0 && ProcessHandle.of(pid).map(h->!h.isAlive()).orElse(true)) throw new IllegalStateException("Processo Kafka terminou. Consulte logs/manager-kafka.log");
   Thread.sleep(1000);
  }
  throw new IllegalStateException("Timeout aguardando Kafka. Consulte logs/manager-kafka.log");
 }
 public void createTopics() throws Exception {
  if(!brokerUp()) throw new IllegalStateException("Kafka offline em "+bootstrap());
  TopicFile tf=new ObjectMapper(new YAMLFactory()).readValue(c.kafka().topicsFile().toFile(),TopicFile.class);
  try(KafkaAdminService a=new KafkaAdminService(bootstrap())){
   for(Topic t:tf.topics()){ boolean made=a.create(t.name(),t.partitions(),(short)t.replicationFactor()); System.out.println((made?"CRIADO: ":"JÁ EXISTE: ")+t.name()); }
  }
 }
 public void status() throws Exception {
  System.out.println("Kafka: "+(brokerUp()?"ONLINE":"OFFLINE")+" ("+bootstrap()+")");
  if(c.ui().enabled()) System.out.println("Kafbat UI: "+(uiUp()?"ONLINE":"OFFLINE")+" (http://"+c.ui().host()+":"+c.ui().port()+")");
 }
 public void stop() throws Exception { stopPid(uiPid,"Kafbat UI"); stopPid(kafkaPid,"Kafka"); }
 private void stopPid(Path file,String label) throws Exception {
  long pid=readPid(file); if(pid<1){System.out.println(label+": PID não registrado.");return;}
  Optional<ProcessHandle> op=ProcessHandle.of(pid);
  if(op.isEmpty()||!op.get().isAlive()){Files.deleteIfExists(file);System.out.println(label+": já parado.");return;}
  ProcessHandle h=op.get(); h.destroy();
  for(int i=0;i<15&&h.isAlive();i++) Thread.sleep(1000);
  if(h.isAlive()){h.destroyForcibly();h.onExit().get(5,TimeUnit.SECONDS);}
  Files.deleteIfExists(file); System.out.println(label+" encerrado (PID "+pid+").");
 }
 private long readPid(Path p){try{return Files.exists(p)?Long.parseLong(Files.readString(p).trim()):-1;}catch(Exception e){return -1;}}
 private boolean uiUp(){
  try { var req=HttpRequest.newBuilder(URI.create("http://"+c.ui().host()+":"+c.ui().port()+"/")).timeout(Duration.ofSeconds(2)).GET().build();
   return HttpClient.newHttpClient().send(req,HttpResponse.BodyHandlers.discarding()).statusCode()<500;
  } catch(Exception e){return false;}
 }
 private void startUi() throws Exception {
  if(uiUp()){System.out.println("Kafbat UI já está ativo.");return;}
  if(c.ui().jar()==null||!Files.exists(c.ui().jar())) throw new IllegalStateException("JAR Kafbat UI não encontrado: "+c.ui().jar());
  Path java=Path.of(System.getProperty("java.home"),"bin","java.exe");
  Path local=c.ui().jar().getParent().resolve("application-local.yml");
  List<String> args=new ArrayList<>(List.of(java.toString(),"-Xms128m","-Xmx512m"));
  if(Files.exists(local)) args.add("-Dspring.config.additional-location=file:"+local.toString().replace("\\","/"));
  args.addAll(List.of("-jar",c.ui().jar().toString()));
  Path log=c.kafka().home().resolve("logs/manager-kafbat-ui.log");
  Files.createDirectories(log.getParent());
  Process p=new ProcessBuilder(args).directory(c.ui().jar().getParent().toFile()).redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.appendTo(log.toFile())).start();
  Files.writeString(uiPid,Long.toString(p.pid()));
  long end=System.nanoTime()+Duration.ofSeconds(c.ui().startupTimeoutSeconds()).toNanos();
  while(System.nanoTime()<end){if(uiUp()){System.out.println("Kafbat UI ONLINE: http://"+c.ui().host()+":"+c.ui().port());return;} if(!p.isAlive())break;Thread.sleep(1000);}
  throw new IllegalStateException("Kafbat UI não iniciou. Consulte logs/manager-kafbat-ui.log");
 }
 public record TopicFile(List<Topic> topics) {}
 public record Topic(String name,int partitions,int replicationFactor) {}
}
