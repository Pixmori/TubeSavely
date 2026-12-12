import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/app_services_providers.dart';
import '../../../data/models/task_model.dart';
import '../../../data/repositories/task_repository.dart';
import '../../../utils/logger.dart';

@immutable
class TaskState {
  final List<TaskModel> tasks;
  final bool isLoading;
  final bool hasMore;
  final int currentPage;
  final TaskType? selectedTaskType;

  const TaskState({
    this.tasks = const [],
    this.isLoading = false,
    this.hasMore = true,
    this.currentPage = 0,
    this.selectedTaskType,
  });

  TaskState copyWith({
    List<TaskModel>? tasks,
    bool? isLoading,
    bool? hasMore,
    int? currentPage,
    TaskType? Function()? selectedTaskType,
  }) {
    return TaskState(
      tasks: tasks ?? this.tasks,
      isLoading: isLoading ?? this.isLoading,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      selectedTaskType: selectedTaskType != null
          ? selectedTaskType()
          : this.selectedTaskType,
    );
  }
}

class TaskNotifier extends Notifier<TaskState> {
  static const int pageSize = 10;
  late final TaskRepository _taskRepository;

  @override
  TaskState build() {
    _taskRepository = ref.read(taskRepositoryProvider);
    Future.microtask(() => loadTasks());
    return const TaskState();
  }

  Future<void> loadTasks({bool refresh = false}) async {
    if (state.isLoading) return;

    try {
      state = state.copyWith(
        isLoading: true,
        currentPage: refresh ? 0 : state.currentPage,
        tasks: refresh ? const [] : state.tasks,
      );

      final page = refresh ? 0 : state.currentPage;
      final newTasks = await _taskRepository.getTaskList(
        skip: page * pageSize,
        limit: pageSize,
        taskType: state.selectedTaskType,
      );

      if (newTasks.isEmpty) {
        state = state.copyWith(hasMore: false);
      } else {
        state = state.copyWith(
          tasks: [...state.tasks, ...newTasks],
          currentPage: page + 1,
          hasMore: newTasks.length >= pageSize,
        );
      }
    } catch (e) {
      Logger.e('Error loading tasks: $e');
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> refreshTasks() => loadTasks(refresh: true);

  Future<void> loadMoreTasks() async {
    if (state.isLoading || !state.hasMore) return;
    await loadTasks();
  }

  Future<void> filterByTaskType(TaskType? taskType) async {
    if (state.selectedTaskType == taskType) return;
    state = state.copyWith(selectedTaskType: () => taskType);
    await refreshTasks();
  }

  Future<bool> cancelTask(int taskId) async {
    try {
      state = state.copyWith(isLoading: true);
      final success = await _taskRepository.cancelTask(taskId);
      if (success) {
        final next = state.tasks.map((t) {
          if (t.id == taskId) {
            return t.copyWith(status: TaskStatus.canceled);
          }
          return t;
        }).toList();
        state = state.copyWith(tasks: next);
      }
      return success;
    } catch (e) {
      Logger.e('Error canceling task: $e');
      return false;
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }
}

final taskProvider = NotifierProvider<TaskNotifier, TaskState>(
  TaskNotifier.new,
);
