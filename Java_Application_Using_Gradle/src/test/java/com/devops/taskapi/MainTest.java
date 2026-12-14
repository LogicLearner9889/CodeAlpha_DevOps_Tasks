package com.devops.taskapi;

import static org.assertj.core.api.Assertions.assertThat;

import com.devops.taskapi.service.TaskService;
import com.devops.taskapi.web.ApiServer;
import java.net.ServerSocket;
import org.junit.jupiter.api.Test;

class MainTest {
    @Test
    void healthCheckSucceedsAgainstRunningServer() throws Exception {
        try (ApiServer server = new ApiServer(0, new TaskService(), "test")) {
            server.start();
            assertThat(Main.healthCheck(server.port())).isTrue();
        }
    }

    @Test
    void healthCheckFailsWhenNothingListens() throws Exception {
        int freePort;
        try (ServerSocket socket = new ServerSocket(0)) {
            freePort = socket.getLocalPort();
        }
        assertThat(Main.healthCheck(freePort)).isFalse();
    }

    @Test
    void buildInfoFallsBackToDevWhenUnfiltered() {
        assertThat(BuildInfo.version()).isNotBlank();
    }
}
