package com.devops.taskapi;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Map;
import org.junit.jupiter.api.Test;

class AppConfigTest {
    @Test
    void usesDefaultPort() {
        assertThat(AppConfig.fromEnv(Map.of(), "1.0").port()).isEqualTo(8080);
    }

    @Test
    void readsPortFromEnvironment() {
        assertThat(AppConfig.fromEnv(Map.of("PORT", " 9090 "), "1.0").port()).isEqualTo(9090);
    }

    @Test
    void rejectsNonNumericPort() {
        assertThatThrownBy(() -> AppConfig.fromEnv(Map.of("PORT", "abc"), "1.0"))
                .isInstanceOf(IllegalArgumentException.class).hasMessageContaining("integer");
    }

    @Test
    void rejectsOutOfRangePort() {
        assertThatThrownBy(() -> AppConfig.fromEnv(Map.of("PORT", "70000"), "1.0"))
                .isInstanceOf(IllegalArgumentException.class).hasMessageContaining("between");
    }
}
