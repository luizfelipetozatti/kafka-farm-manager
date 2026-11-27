package dev.luiz.kafkafarm;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.dataformat.yaml.YAMLFactory;
import java.nio.file.*;
public record AppConfig(Kafka kafka, Ui ui) {
 public record Kafka(Path home,String host,int port,String heapMin,String heapMax,Path topicsFile,int startupTimeoutSeconds) {}
 public record Ui(boolean enabled,Path jar,String host,int port,int startupTimeoutSeconds) {}
 public static AppConfig load(Path file) throws Exception {
  Path f=file.toAbsolutePath().normalize();
  AppConfig c=new ObjectMapper(new YAMLFactory()).readValue(f.toFile(),AppConfig.class);
  Path dir=f.getParent();
  Kafka k=c.kafka(); Ui u=c.ui();
  return new AppConfig(new Kafka(resolve(dir,k.home()),k.host(),k.port(),k.heapMin(),k.heapMax(),resolve(dir,k.topicsFile()),k.startupTimeoutSeconds()),
   new Ui(u.enabled(),resolve(dir,u.jar()),u.host(),u.port(),u.startupTimeoutSeconds()));
 }
 private static Path resolve(Path d,Path p){ return p==null?null:(p.isAbsolute()?p:d.resolve(p)).normalize(); }
}
