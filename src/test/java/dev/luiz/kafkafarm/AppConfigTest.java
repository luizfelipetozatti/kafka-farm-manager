package dev.luiz.kafkafarm;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import java.nio.file.*;
import static org.junit.jupiter.api.Assertions.*;
class AppConfigTest {
 @TempDir Path temp;
 @Test void resolvesRelativePathsFromConfigLocation() throws Exception {
  Path file=temp.resolve("application.yml");
  Files.writeString(file, "kafka:\n  home: kafka\n  host: 127.0.0.1\n  port: 19092\n  heapMin: 256M\n  heapMax: 512M\n  topicsFile: topics.yml\n  startupTimeoutSeconds: 30\nui:\n  enabled: false\n  jar: ui.jar\n  host: 127.0.0.1\n  port: 8080\n  startupTimeoutSeconds: 30\n");
  AppConfig c=AppConfig.load(file);
  assertEquals(temp.resolve("kafka"),c.kafka().home());
  assertEquals(temp.resolve("topics.yml"),c.kafka().topicsFile());
  assertFalse(c.ui().enabled());
 }
}
