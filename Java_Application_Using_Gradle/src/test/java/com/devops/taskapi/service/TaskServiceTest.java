package com.devops.taskapi.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.devops.taskapi.model.Task;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class TaskServiceTest {
    private TaskService service;

    @BeforeEach
    void setUp() {
        service = new TaskService();
    }

    @Test
    void createTrimsTitleAndAssignsIncreasingIds() {
        Task first = service.create("  Write docs  ");
        Task second = service.create("Ship it");
        assertThat(first.title()).isEqualTo("Write docs");
        assertThat(second.id()).isGreaterThan(first.id());
        assertThat(first.done()).isFalse();
    }

    @Test
    void createRejectsBlankAndTooLongTitles() {
        assertThatThrownBy(() -> service.create("   ")).isInstanceOf(ApiException.class)
                .extracting(e -> ((ApiException) e).status()).isEqualTo(422);
        assertThatThrownBy(() -> service.create(null)).isInstanceOf(ApiException.class);
        assertThatThrownBy(() -> service.create("x".repeat(TaskService.MAX_TITLE_LENGTH + 1)))
                .isInstanceOf(ApiException.class).hasMessageContaining("at most");
    }

    @Test
    void completeMarksTaskDone() {
        Task task = service.create("Deploy");
        assertThat(service.complete(task.id()).done()).isTrue();
        assertThat(service.get(task.id()).done()).isTrue();
    }

    @Test
    void listIsSortedById() {
        service.create("a");
        service.create("b");
        assertThat(service.list()).extracting(Task::title).containsExactly("a", "b");
    }

    @Test
    void deleteRemovesTaskAndMissingIdsReturn404() {
        Task task = service.create("temp");
        service.delete(task.id());
        assertThatThrownBy(() -> service.get(task.id())).isInstanceOf(ApiException.class)
                .extracting(e -> ((ApiException) e).status()).isEqualTo(404);
        assertThatThrownBy(() -> service.delete(999)).isInstanceOf(ApiException.class);
        assertThatThrownBy(() -> service.complete(999)).isInstanceOf(ApiException.class);
    }
}
