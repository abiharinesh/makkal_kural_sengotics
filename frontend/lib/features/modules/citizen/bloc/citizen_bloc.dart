import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:makkal_kural/core/api/api_exceptions.dart';
import 'package:makkal_kural/core/models/pole_model.dart';
import 'package:makkal_kural/features/modules/admin/data/models/complaint_model.dart';
import 'package:makkal_kural/features/modules/citizen/data/citizen_repository.dart';

// --- Events ---
abstract class CitizenEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class LoadCitizenDashboard extends CitizenEvent {}

class SubmitComplaint extends CitizenEvent {
  final int poleId;
  final String complaintType;
  final String description;
  final String urgencyLevel;

  SubmitComplaint({
    required this.poleId,
    required this.complaintType,
    required this.description,
    required this.urgencyLevel,
  });

  @override
  List<Object?> get props => [poleId, complaintType, description, urgencyLevel];
}

class SubmitCitizenFeedback extends CitizenEvent {
  final int rating;
  final String? entityType;
  final String? comment;

  SubmitCitizenFeedback({
    required this.rating,
    this.entityType,
    this.comment,
  });

  @override
  List<Object?> get props => [rating, entityType, comment];
}

// --- States ---
abstract class CitizenState extends Equatable {
  @override
  List<Object?> get props => [];
}

class CitizenInitial extends CitizenState {}

class CitizenLoading extends CitizenState {}

class CitizenDashboardLoaded extends CitizenState {
  final List<PoleModel> poles;
  final List<ComplaintModel> complaints;
  final Map<String, dynamic> voiceHistory;
  final List<Map<String, dynamic>> announcements;

  CitizenDashboardLoaded({
    required this.poles,
    required this.complaints,
    this.voiceHistory = const {},
    this.announcements = const [],
  });

  @override
  List<Object?> get props => [poles, complaints, voiceHistory, announcements];
}

class CitizenComplaintSubmitting extends CitizenState {}

class CitizenComplaintSubmitSuccess extends CitizenState {
  final String message;
  CitizenComplaintSubmitSuccess(this.message);

  @override
  List<Object?> get props => [message];
}

class CitizenError extends CitizenState {
  final String message;
  CitizenError(this.message);

  @override
  List<Object?> get props => [message];
}

// --- BLoC ---
class CitizenBloc extends Bloc<CitizenEvent, CitizenState> {
  final CitizenRepository _repo;

  CitizenBloc({CitizenRepository? repo})
      : _repo = repo ?? CitizenRepository(),
        super(CitizenInitial()) {
    on<LoadCitizenDashboard>(_onLoadDashboard);
    on<SubmitComplaint>(_onSubmitComplaint);
    on<SubmitCitizenFeedback>(_onSubmitFeedback);
  }

  Future<void> _onLoadDashboard(
    LoadCitizenDashboard event,
    Emitter<CitizenState> emit,
  ) async {
    emit(CitizenLoading());
    try {
      final poles = await _repo.listPoles();
      final complaints = await _repo.listComplaints();
      Map<String, dynamic> voiceHistory = {};
      try {
        voiceHistory = await _repo.getVoiceHistory();
      } catch (_) {
        // Fallback for issues fetching history or no phone linked
      }
      List<Map<String, dynamic>> announcements = [];
      try {
        announcements = await _repo.listAnnouncements();
      } catch (_) {
        // Fallback if no announcements configured
      }
      emit(CitizenDashboardLoaded(
        poles: poles,
        complaints: complaints,
        voiceHistory: voiceHistory,
        announcements: announcements,
      ));
    } on ApiException catch (e) {
      emit(CitizenError(e.message));
    } catch (e) {
      emit(CitizenError('Failed to load dashboard: ${e.toString()}'));
    }
  }

  Future<void> _onSubmitComplaint(
    SubmitComplaint event,
    Emitter<CitizenState> emit,
  ) async {
    emit(CitizenComplaintSubmitting());
    try {
      await _repo.raiseComplaint(
        poleId: event.poleId,
        complaintType: event.complaintType,
        description: event.description,
        urgencyLevel: event.urgencyLevel,
      );
      emit(CitizenComplaintSubmitSuccess('Complaint raised successfully.'));
      add(LoadCitizenDashboard());
    } on ApiException catch (e) {
      emit(CitizenError(e.message));
    } catch (e) {
      emit(CitizenError('Failed to raise complaint: ${e.toString()}'));
    }
  }

  Future<void> _onSubmitFeedback(
    SubmitCitizenFeedback event,
    Emitter<CitizenState> emit,
  ) async {
    try {
      await _repo.submitFeedback(
        rating: event.rating,
        entityType: event.entityType,
        comment: event.comment,
      );
      emit(CitizenComplaintSubmitSuccess('Thank you! Your feedback has been submitted.'));
      add(LoadCitizenDashboard());
    } on ApiException catch (e) {
      emit(CitizenError(e.message));
    } catch (e) {
      emit(CitizenError('Failed to submit feedback: ${e.toString()}'));
    }
  }
}
