package com.devops.taskapi;

import com.devops.taskapi.service.TaskService;
import com.devops.taskapi.web.ApiServer;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/** Application entry point. Supports a {@code --healthcheck} flag used by the Docker HEALTHCHECK. */
public final class Main {
    private static final Logger LOG = LoggerFactory.getLogger(Main.class);

    private Main() { }

    public static void main(String[] args) {
        AppConfig config;
        try {
            config = AppConfig.fromEnv(System.getenv(), BuildInfo.version());
        } catch (IllegalArgumentException e) {
            System.err.println("Invalid configuration: " + e.getMessage());
            System.exit(2);
            return;
        }

        if (args.length > 0 && "--healthcheck".equals(args[0])) {
            System.exit(healthCheck(config.port()) ? 0 : 1);
            return;
        }

        try {
            ApiServer server = new ApiServer(config.port(), new TaskService(), config.version());
            server.start();
            Runtime.getRuntime().addShutdownHook(new Thread(() -> {
                LOG.info("Shutdown signal received, stopping server");
                server.close();
            }, "shutdown-hook"));
        } catch (IOException e) {
            LOG.error("Cannot start server on port {}: {}", config.port(), e.getMessage());
            System.exit(1);
        }
    }

    /** Returns true when GET /health on the given local port answers 200. */
    static boolean healthCheck(int port) {
        try {
            HttpClient client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(2)).build();
            HttpRequest request = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + "/health"))
                    .timeout(Duration.ofSeconds(3)).GET().build();
            return client.send(request, HttpResponse.BodyHandlers.discarding()).statusCode() == 200;
        } catch (IOException e) {
            return false;
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            return false;
        }
    }
}
