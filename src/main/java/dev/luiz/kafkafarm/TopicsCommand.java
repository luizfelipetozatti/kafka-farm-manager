package dev.luiz.kafkafarm;
import picocli.CommandLine;
@CommandLine.Command(name="topics", description="Cria tópicos declarados no YAML")
public class TopicsCommand extends BaseCommand { public void run() { execute(Manager::createTopics); } }
