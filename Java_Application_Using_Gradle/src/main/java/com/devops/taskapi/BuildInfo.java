package com.devops.taskapi;

import java.io.IOException;
import java.io.InputStream;
import java.util.Properties;

/** Reads the version stamped into app.properties by the Gradle build. */
final class BuildInfo {
    private BuildInfo() { }

    static String version() {
        try (InputStream in = BuildInfo.class.getResourceAsStream("/app.properties")) {
            if (in == null) {
                return "dev";
            }
            Properties props = new Properties();
            props.load(in);
            String value = props.getProperty("version", "dev").trim();
            return value.isEmpty() || value.startsWith("$") ? "dev" : value;
        } catch (IOException e) {
            return "dev";
        }
    }
}
