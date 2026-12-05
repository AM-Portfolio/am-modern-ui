import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../internal/domain/entities/notebook_item.dart';
import '../../../internal/domain/entities/notebook_tag.dart';
import '../../../internal/domain/usecases/notebook_usecases.dart';
import 'notebook_state.dart';

class NotebookCubit extends Cubit<NotebookState> {
  final GetNotebookItemsUseCase getNotebookItemsUseCase;
  final CreateNotebookItemUseCase createNotebookItemUseCase;
  final UpdateNotebookItemUseCase updateNotebookItemUseCase;
  final DeleteNotebookItemUseCase deleteNotebookItemUseCase;
  final GetNotebookTagsUseCase getNotebookTagsUseCase;
  final CreateNotebookTagUseCase createNotebookTagUseCase;
  final UpdateNotebookTagUseCase updateNotebookTagUseCase;
  final DeleteNotebookTagUseCase deleteNotebookTagUseCase;

  NotebookCubit({
    required this.getNotebookItemsUseCase,
    required this.createNotebookItemUseCase,
    required this.updateNotebookItemUseCase,
    required this.deleteNotebookItemUseCase,
    required this.getNotebookTagsUseCase,
    required this.createNotebookTagUseCase,
    required this.updateNotebookTagUseCase,
    required this.deleteNotebookTagUseCase,
  }) : super(NotebookInitial());

  Future<void> loadNotebook({String? parentId}) async {
    emit(NotebookLoading());
    try {
      final (items, tags) = await (
        getNotebookItemsUseCase(parentId: parentId),
        getNotebookTagsUseCase(),
      ).wait;
      emit(NotebookLoaded(items: items, tags: tags, currentParentId: parentId));
    } catch (e) {
      emit(NotebookError(e.toString()));
    }
  }

  Future<void> refreshItems({String? parentId}) async {
    if (state is NotebookLoaded) {
      final currentState = state as NotebookLoaded;
      try {
        final items = await getNotebookItemsUseCase(
          parentId: parentId ?? currentState.currentParentId,
        );
        emit(currentState.copyWith(
            items: items,
            currentParentId: parentId ?? currentState.currentParentId));
      } catch (e) {
        emit(NotebookError(e.toString()));
      }
    } else {
      await loadNotebook(parentId: parentId);
    }
  }

  Future<void> createItem(NotebookItem item) async {
    try {
      await createNotebookItemUseCase(item);
      await refreshItems(parentId: item.parentId);
    } catch (e) {
      emit(NotebookError(e.toString()));
    }
  }

  Future<void> updateItem(NotebookItem item) async {
    try {
      await updateNotebookItemUseCase(item);
      await refreshItems(parentId: item.parentId);
    } catch (e) {
      emit(NotebookError(e.toString()));
    }
  }

  Future<void> deleteItem(String itemId, {String? parentId}) async {
    try {
      await deleteNotebookItemUseCase(itemId);
      await refreshItems(parentId: parentId);
    } catch (e) {
      emit(NotebookError(e.toString()));
    }
  }

  Future<void> createTag(NotebookTag tag) async {
    try {
      await createNotebookTagUseCase(tag);
      if (state is NotebookLoaded) {
        final currentState = state as NotebookLoaded;
        final tags = await getNotebookTagsUseCase();
        emit(currentState.copyWith(tags: tags));
      }
    } catch (e) {
      emit(NotebookError(e.toString()));
    }
  }
}
