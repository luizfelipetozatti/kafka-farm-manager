package dev.luiz.kafkafarm;
import picocli.CommandLine;
@CommandLine.Command(name="start", description="Inicia Kafka, tópicos e Kafbat UI")
public class StartCommand extends BaseCommand { public void run() { execute(Manager::start); } }
