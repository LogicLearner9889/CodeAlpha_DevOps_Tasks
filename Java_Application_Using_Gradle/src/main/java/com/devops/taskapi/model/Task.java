package com.devops.taskapi.model;

/** A single task. {@code createdAt} is an ISO-8601 UTC timestamp. */
public record Task(long id, String title, boolean done, String createdAt) { }
