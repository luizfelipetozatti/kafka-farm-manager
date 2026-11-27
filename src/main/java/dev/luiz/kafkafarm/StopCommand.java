package dev.luiz.kafkafarm;
import picocli.CommandLine;
@CommandLine.Command(name="stop", description="Encerra Kafka e Kafbat UI")
public class StopCommand extends BaseCommand { public void run() { execute(Manager::stop); } }
