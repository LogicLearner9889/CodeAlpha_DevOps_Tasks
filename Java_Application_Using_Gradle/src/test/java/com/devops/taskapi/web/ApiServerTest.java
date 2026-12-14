package com.devops.taskapi.web;

import static org.assertj.core.api.Assertions.assertThat;

import com.devops.taskapi.service.TaskService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpRequest.BodyPublishers;
import java.net.http.HttpResponse;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

class ApiServerTest {
    private static ApiServer server;
    private static HttpClient client;
    private static String base;
    private static final ObjectMapper MAPPER = new ObjectMapper();

    @BeforeAll
    static void start() throws Exception {
        server = new ApiServer(0, new TaskService(), "test-version");
        server.start();
        base = "http://127.0.0.1:" + server.port();
        client = HttpClient.newHttpClient();
    }

    @AfterAll
    static void stop() {
        server.close();
    }

    private static HttpResponse<String> call(String method, String path, String body, String contentType)
            throws Exception {
        HttpRequest.Builder builder = HttpRequest.newBuilder(URI.create(base + path));
        if (contentType != null) {
            builder.header("Content-Type", contentType);
        }
        builder.method(method, body == null ? BodyPublishers.noBody() : BodyPublishers.ofString(body));
        return client.send(builder.build(), HttpResponse.BodyHandlers.ofString());
    }

    private static HttpResponse<String> json(String method, String path, String body) throws Exception {
        return call(method, path, body, "application/json");
    }

    @Test
    void healthReportsVersion() throws Exception {
        HttpResponse<String> response = call("GET", "/health", null, null);
        JsonNode node = MAPPER.readTree(response.body());
        assertThat(response.statusCode()).isEqualTo(200);
        assertThat(node.get("status").asText()).isEqualTo("UP");
        assertThat(node.get("version").asText()).isEqualTo("test-version");
    }

    @Test
    void fullTaskLifecycle() throws Exception {
        HttpResponse<String> created = json("POST", "/api/tasks", "{\"title\":\"Learn Gradle\"}");
        assertThat(created.statusCode()).isEqualTo(201);
        long id = MAPPER.readTree(created.body()).get("id").asLong();

        assertThat(json("GET", "/api/tasks/" + id, null).statusCode()).isEqualTo(200);
        HttpResponse<String> completed = json("POST", "/api/tasks/" + id + "/complete", null);
        assertThat(MAPPER.readTree(completed.body()).get("done").asBoolean()).isTrue();
        assertThat(json("GET", "/api/tasks", null).body()).contains("Learn Gradle");
        assertThat(json("DELETE", "/api/tasks/" + id, null).statusCode()).isEqualTo(204);
        assertThat(json("GET", "/api/tasks/" + id, null).statusCode()).isEqualTo(404);
    }

    @Test
    void validationErrorsReturn422() throws Exception {
        assertThat(json("POST", "/api/tasks", "{}").statusCode()).isEqualTo(422);
        assertThat(json("POST", "/api/tasks", "{\"title\":\"  \"}").statusCode()).isEqualTo(422);
    }

    @Test
    void malformedOrMissingBodyReturns400() throws Exception {
        assertThat(json("POST", "/api/tasks", "{not json").statusCode()).isEqualTo(400);
        assertThat(json("POST", "/api/tasks", "null").statusCode()).isEqualTo(400);
        assertThat(json("POST", "/api/tasks", null).statusCode()).isEqualTo(400);
        assertThat(json("POST", "/api/tasks", "{\"title\":\"x\",\"extra\":1}").statusCode()).isEqualTo(400);
    }

    @Test
    void wrongContentTypeReturns415() throws Exception {
        assertThat(call("POST", "/api/tasks", "{\"title\":\"x\"}", "text/plain").statusCode()).isEqualTo(415);
    }

    @Test
    void oversizedBodyReturns413() throws Exception {
        String big = "{\"title\":\"" + "a".repeat(70_000) + "\"}";
        assertThat(json("POST", "/api/tasks", big).statusCode()).isEqualTo(413);
    }

    @Test
    void badIdsAndUnknownPathsAreHandled() throws Exception {
        assertThat(json("GET", "/api/tasks/abc", null).statusCode()).isEqualTo(400);
        assertThat(json("GET", "/api/tasks/0", null).statusCode()).isEqualTo(400);
        assertThat(json("GET", "/api/tasks/99999", null).statusCode()).isEqualTo(404);
        assertThat(json("GET", "/api/tasks/1/unknown", null).statusCode()).isEqualTo(404);
        assertThat(json("GET", "/nope", null).statusCode()).isEqualTo(404);
        assertThat(json("GET", "/healthz", null).statusCode()).isEqualTo(404);
    }

    @Test
    void wrongMethodsReturn405() throws Exception {
        assertThat(json("PUT", "/api/tasks", null).statusCode()).isEqualTo(405);
        assertThat(json("PUT", "/api/tasks/1", null).statusCode()).isEqualTo(405);
        assertThat(json("GET", "/api/tasks/1/complete", null).statusCode()).isEqualTo(405);
        assertThat(json("POST", "/health", null).statusCode()).isEqualTo(405);
    }

    @Test
    void errorBodyIsStructuredJson() throws Exception {
        JsonNode node = MAPPER.readTree(json("GET", "/api/tasks/424242", null).body());
        assertThat(node.get("error").get("status").asInt()).isEqualTo(404);
        assertThat(node.get("error").get("message").asText()).contains("not found");
    }
}
