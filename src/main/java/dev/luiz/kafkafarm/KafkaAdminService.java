package dev.luiz.kafkafarm;
import org.apache.kafka.clients.admin.*;
import org.apache.kafka.common.errors.TopicExistsException;
import java.time.Duration;
import java.util.List;
import java.util.concurrent.TimeUnit;
public class KafkaAdminService implements AutoCloseable {
 private final Admin admin;
 public KafkaAdminService(String bootstrap){ admin=Admin.create(java.util.Map.of(AdminClientConfig.BOOTSTRAP_SERVERS_CONFIG,bootstrap,AdminClientConfig.CLIENT_ID_CONFIG,"kafka-farm-manager")); }
 public boolean available(){ try { admin.describeCluster().nodes().get(3,TimeUnit.SECONDS); return true; } catch(Exception e){ return false; } }
 public boolean create(String name,int partitions,short replicas) throws Exception {
  try { admin.createTopics(List.of(new NewTopic(name,partitions,replicas))).all().get(10,TimeUnit.SECONDS); return true; }
  catch(java.util.concurrent.ExecutionException e){ if(e.getCause() instanceof TopicExistsException) return false; throw e; }
 }
 public void close(){ admin.close(Duration.ofSeconds(2)); }
}
