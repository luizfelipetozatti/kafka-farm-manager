package dev.luiz.kafkafarm;
import picocli.CommandLine;
@CommandLine.Command(name="kafka-farm-manager", mixinStandardHelpOptions=true, description="Gerencia Kafka local e Kafbat UI.",
 subcommands={StartCommand.class,StopCommand.class,StatusCommand.class,TopicsCommand.class})
public class Main { public static void main(String[] args){ System.exit(new CommandLine(new Main()).execute(args)); } }
