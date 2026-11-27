package dev.luiz.kafkafarm;
import picocli.CommandLine;
@CommandLine.Command(name="status", description="Mostra status dos serviços")
public class StatusCommand extends BaseCommand { public void run() { execute(Manager::status); } }
