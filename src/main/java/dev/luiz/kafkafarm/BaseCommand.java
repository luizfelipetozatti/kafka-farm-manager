package dev.luiz.kafkafarm;
import picocli.CommandLine;
import java.nio.file.Path;
abstract class BaseCommand implements Runnable {
 @CommandLine.Option(names={"-c","--config"}, defaultValue="application.yml", description="Arquivo de configuração")
 Path config;
 Manager manager() throws Exception { return new Manager(AppConfig.load(config)); }
 void execute(Work work) { try { work.run(manager()); } catch(Exception e) { System.err.println("ERRO: "+e.getMessage()); if(Boolean.getBoolean("kfm.debug")) e.printStackTrace(); throw new CommandLine.ExecutionException(new CommandLine(this),e.getMessage(),e); } }
 @FunctionalInterface interface Work { void run(Manager m) throws Exception; }
}
