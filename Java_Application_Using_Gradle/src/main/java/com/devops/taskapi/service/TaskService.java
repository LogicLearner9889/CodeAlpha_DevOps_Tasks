package com.devops.taskapi.service;

import com.devops.taskapi.model.Task;
import java.time.Instant;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ConcurrentMap;
import java.util.concurrent.atomic.AtomicLong;

/** Thread-safe in-memory task store with input validation. */
public class TaskService {
    static final int MAX_TITLE_LENGTH = 120;
    static final int MAX_TASKS = 10_000;

    private final ConcurrentMap<Long, Task> tasks = new ConcurrentHashMap<>();
    private final AtomicLong sequence = new AtomicLong();

    public Task create(String title) {
        String clean = title == null ? "" : title.strip();
        if (clean.isEmpty()) {
            throw new ApiException(422, "Field 'title' is required and must not be blank");
        }
        if (clean.length() > MAX_TITLE_LENGTH) {
            throw new ApiException(422, "Field 'title' must be at most " + MAX_TITLE_LENGTH + " characters");
        }
        if (tasks.size() >= MAX_TASKS) {
            throw new ApiException(507, "Task limit reached");
        }
        long id = sequence.incrementAndGet();
        Task task = new Task(id, clean, false, Instant.now().toString());
        tasks.put(id, task);
        return task;
    }

    public List<Task> list() {
        return tasks.values().stream().sorted(Comparator.comparingLong(Task::id)).toList();
    }

    public Task get(long id) {
        Task task = tasks.get(id);
        if (task == null) {
            throw notFound(id);
        }
        return task;
    }

    public Task complete(long id) {
        Task updated = tasks.computeIfPresent(id, (key, t) -> new Task(t.id(), t.title(), true, t.createdAt()));
        if (updated == null) {
            throw notFound(id);
        }
        return updated;
    }

    public void delete(long id) {
        if (tasks.remove(id) == null) {
            throw notFound(id);
        }
    }

    private static ApiException notFound(long id) {
        return new ApiException(404, "Task " + id + " not found");
    }
}
