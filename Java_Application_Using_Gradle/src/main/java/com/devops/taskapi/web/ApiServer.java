package com.devops.taskapi.web;

import com.devops.taskapi.service.ApiException;
import com.devops.taskapi.service.TaskService;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.Headers;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpHandler;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/** Minimal JSON REST API built on the JDK HTTP server, with centralised error handling. */
public final class ApiServer implements AutoCloseable {
    private static final Logger LOG = LoggerFactory.getLogger(ApiServer.class);
    private static final int MAX_BODY_BYTES = 64 * 1024;
    private static final String BASE = "/api/tasks";

    /** Request body for POST /api/tasks. */
    public record CreateTaskRequest(String title) { }

    @FunctionalInterface
    private interface Handler {
        void handle(HttpExchange exchange) throws Exception;
    }

    private final HttpServer server;
    private final ExecutorService executor = Executors.newFixedThreadPool(8);
    private final ObjectMapper mapper = new ObjectMapper();
    private final TaskService service;
    private final String version;
    private final long startedAtNanos = System.nanoTime();

    public ApiServer(int port, TaskService service, String version) throws IOException {
        this.service = service;
        this.version = version;
        this.server = HttpServer.create(new InetSocketAddress(port), 0);
        server.createContext("/health", safe(this::health));
        server.createContext(BASE, safe(this::tasks));
        server.createContext("/", safe(exchange -> {
            throw new ApiException(404, "Resource not found");
        }));
        server.setExecutor(executor);
    }

    public void start() {
        server.start();
        LOG.info("Task API {} listening on port {}", version, port());
    }

    public int port() {
        return server.getAddress().getPort();
    }

    @Override
    public void close() {
        server.stop(1);
        executor.shutdown();
    }

    // ---------- handlers ----------

    private void health(HttpExchange ex) throws IOException {
        requireMethod(ex, "GET");
        if (!"/health".equals(ex.getRequestURI().getPath())) {
            throw new ApiException(404, "Resource not found");
        }
        long uptime = (System.nanoTime() - startedAtNanos) / 1_000_000_000L;
        send(ex, 200, Map.of("status", "UP", "version", version, "uptimeSeconds", uptime));
    }

    private void tasks(HttpExchange ex) throws IOException {
        String method = ex.getRequestMethod();
        String rest = ex.getRequestURI().getPath().substring(BASE.length());

        if (rest.isEmpty() || "/".equals(rest)) {
            switch (method) {
                case "GET" -> send(ex, 200, service.list());
                case "POST" -> {
                    CreateTaskRequest request = readBody(ex, CreateTaskRequest.class);
                    send(ex, 201, service.create(request.title()));
                }
                default -> throw new ApiException(405, "Method not allowed");
            }
            return;
        }

        String[] parts = rest.substring(1).split("/");
        long id = parseId(parts[0]);
        if (parts.length == 1) {
            switch (method) {
                case "GET" -> send(ex, 200, service.get(id));
                case "DELETE" -> {
                    service.delete(id);
                    send(ex, 204, null);
                }
                default -> throw new ApiException(405, "Method not allowed");
            }
        } else if (parts.length == 2 && "complete".equals(parts[1])) {
            requireMethod(ex, "POST");
            send(ex, 200, service.complete(id));
        } else {
            throw new ApiException(404, "Resource not found");
        }
    }

    // ---------- helpers ----------

    private HttpHandler safe(Handler handler) {
        return exchange -> {
            try {
                handler.handle(exchange);
            } catch (ApiException e) {
                sendError(exchange, e.status(), e.getMessage());
            } catch (Exception e) {
                LOG.error("Unhandled error for {} {}", exchange.getRequestMethod(),
                        exchange.getRequestURI().getPath(), e);
                sendError(exchange, 500, "Internal server error");
            } finally {
                exchange.close();
            }
        };
    }

    private static void requireMethod(HttpExchange ex, String expected) {
        if (!expected.equals(ex.getRequestMethod())) {
            throw new ApiException(405, "Method not allowed");
        }
    }

    private static long parseId(String raw) {
        try {
            long id = Long.parseLong(raw);
            if (id < 1) {
                throw new ApiException(400, "Task id must be a positive integer");
            }
            return id;
        } catch (NumberFormatException e) {
            throw new ApiException(400, "Task id must be a positive integer");
        }
    }

    private <T> T readBody(HttpExchange ex, Class<T> type) throws IOException {
        String contentType = ex.getRequestHeaders().getFirst("Content-Type");
        if (contentType == null || !contentType.toLowerCase(java.util.Locale.ROOT).startsWith("application/json")) {
            throw new ApiException(415, "Content-Type must be application/json");
        }
        byte[] body = ex.getRequestBody().readNBytes(MAX_BODY_BYTES + 1);
        if (body.length > MAX_BODY_BYTES) {
            throw new ApiException(413, "Request body too large");
        }
        if (body.length == 0) {
            throw new ApiException(400, "Request body is required");
        }
        try {
            T value = mapper.readValue(body, type);
            if (value == null) {
                throw new ApiException(400, "Request body must be a JSON object");
            }
            return value;
        } catch (JsonProcessingException e) {
            throw new ApiException(400, "Malformed JSON request body");
        }
    }

    private void sendError(HttpExchange ex, int status, String message) throws IOException {
        send(ex, status, Map.of("error", Map.of("status", status, "message", message)));
    }

    private void send(HttpExchange ex, int status, Object payload) throws IOException {
        Headers headers = ex.getResponseHeaders();
        headers.set("Content-Type", "application/json; charset=utf-8");
        headers.set("X-Content-Type-Options", "nosniff");
        headers.set("Cache-Control", "no-store");
        if (status == 204) {
            ex.sendResponseHeaders(204, -1);
        } else {
            byte[] body = mapper.writeValueAsBytes(payload);
            ex.sendResponseHeaders(status, body.length);
            try (OutputStream out = ex.getResponseBody()) {
                out.write(body);
            }
        }
        LOG.info("{} {} -> {}", ex.getRequestMethod(), ex.getRequestURI().getPath(), status);
    }
}
