import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;
import 'package:unievent_360/core/constants/firestore_paths.dart';
import 'package:unievent_360/data/models/venue_model.dart';
import 'package:unievent_360/data/services/cloudinary_service.dart';
import 'test_clock.dart';

/// Whole-day shift that keeps the fixtures ahead of the real clock.
final Duration venueShift = testShiftFrom(DateTime.utc(2026, 11, 1));


/// Records uploads instead of calling Cloudinary.
class FakeCloudinary extends CloudinaryService {
  FakeCloudinary({this.failAfter});

  /// Throw on upload number [failAfter] + 1 (null = never).
  int? failAfter;
  final List<String> uploaded = [];

  @override
  Future<String> uploadImage(XFile file, {String folder = 'misc'}) async {
    final limit = failAfter;
    if (limit != null && uploaded.length >= limit) {
      throw Exception('network');
    }
    uploaded.add(file.path);
    return 'https://cdn.test/$folder/${uploaded.length}.jpg';
  }
}

VenueModel testVenue(
  String id, {
  String name = 'Main Auditorium',
  String campus = 'Baghdad-ul-Jadeed Campus',
  String type = 'Auditorium',
  int capacity = 500,
  List<String> facilities = const ['Wi-Fi', 'AC'],
  List<String> photos = const [],
  bool active = true,
  bool maintenance = false,
  String? phone,
}) => VenueModel(
  id: id,
  name: name,
  searchName: name.toLowerCase(),
  campus: campus,
  description: '',
  capacity: capacity,
  type: type,
  facilities: facilities,
  photoUrls: photos,
  lat: 29.379,
  lng: 71.7647,
  address: 'IUB, Bahawalpur',
  phone: phone,
  isActive: active,
  isUnderMaintenance: maintenance,
  createdBy: 'ad',
  createdAt: DateTime.utc(2026, 9, 1).add(venueShift),
  updatedAt: DateTime.utc(2026, 9, 1).add(venueShift),
);

Future<void> seedVenues(FakeFirebaseFirestore db, List<VenueModel> venues) =>
    Future.wait([
      for (final v in venues) db.doc(FirestorePaths.venue(v.id)).set(v.toMap()),
    ]);

/// Hall (active), Lab (maintenance), Old Room (inactive, Abbasia).
final List<VenueModel> venueWorld = [
  testVenue('v1', name: 'Main Auditorium'),
  testVenue(
    'v2',
    name: 'CS Lab 1',
    type: 'Lab',
    capacity: 60,
    facilities: const ['Wi-Fi', 'Power Backup'],
    maintenance: true,
  ),
  testVenue(
    'v3',
    name: 'Old Room',
    type: 'Classroom',
    campus: 'Abbasia Campus',
    capacity: 40,
    active: false,
  ),
];
