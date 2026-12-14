package com.devops.taskapi;

import java.util.Map;

/** Immutable, validated runtime configuration read from environment variables. */
public record AppConfig(int port, String version) {

    public static AppConfig fromEnv(Map<String, String> env, String version) {
        String raw = env.getOrDefault("PORT", "8080").trim();
        int port;
        try {
            port = Integer.parseInt(raw);
        } catch (NumberFormatException e) {
            throw new IllegalArgumentException("PORT must be an integer, got: '" + raw + "'", e);
        }
        if (port < 0 || port > 65_535) {
            throw new IllegalArgumentException("PORT must be between 0 and 65535, got: " + port);
        }
        return new AppConfig(port, version);
    }
}
