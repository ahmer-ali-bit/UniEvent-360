import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:equatable/equatable.dart';

import 'model_utils.dart';

/// `venues/{venueId}`
class VenueModel extends Equatable {
  const VenueModel({
    required this.id,
    required this.name,
    this.searchName = '',
    this.campus = '',
    this.description = '',
    this.capacity = 0,
    this.type = '',
    this.facilities = const [],
    this.photoUrls = const [],
    this.lat = 0,
    this.lng = 0,
    this.address = '',
    this.phone,
    this.isActive = true,
    this.isUnderMaintenance = false,
    this.createdBy = '',
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String searchName;
  final String campus;
  final String description;
  final int capacity;
  final String type;
  final List<String> facilities;
  final List<String> photoUrls;
  final double lat;
  final double lng;
  final String address;
  final String? phone;
  final bool isActive;
  final bool isUnderMaintenance;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Organizers can only pick venues that are active and not under maintenance.
  bool get isBookable => isActive && !isUnderMaintenance;
  String? get coverUrl => photoUrls.isEmpty ? null : photoUrls.first;
  bool get hasLocation => lat != 0 || lng != 0;

  factory VenueModel.fromMap(Map<String, dynamic> m, String id) => VenueModel(
    id: id,
    name: Fx.str(m['name'], 'Venue'),
    searchName: Fx.str(m['searchName']),
    campus: Fx.str(m['campus']),
    description: Fx.str(m['description']),
    capacity: Fx.integer(m['capacity']),
    type: Fx.str(m['type']),
    facilities: Fx.strList(m['facilities']),
    photoUrls: Fx.strList(m['photoUrls']),
    lat: Fx.dbl(m['lat']),
    lng: Fx.dbl(m['lng']),
    address: Fx.str(m['address']),
    phone: Fx.strOrNull(m['phone']),
    isActive: Fx.boolean(m['isActive'], true),
    isUnderMaintenance: Fx.boolean(m['isUnderMaintenance']),
    createdBy: Fx.str(m['createdBy']),
    createdAt: Fx.dateOrNull(m['createdAt']),
    updatedAt: Fx.dateOrNull(m['updatedAt']),
  );

  Map<String, dynamic> toMap() => {
    'name': name,
    'searchName': searchName.isEmpty ? name.toLowerCase() : searchName,
    'campus': campus,
    'description': description,
    'capacity': capacity,
    'type': type,
    'facilities': facilities,
    'photoUrls': photoUrls,
    'lat': lat,
    'lng': lng,
    'address': address,
    'phone': phone,
    'isActive': isActive,
    'isUnderMaintenance': isUnderMaintenance,
    'createdBy': createdBy,
    'createdAt': Fx.tsOrNull(createdAt),
    'updatedAt': Fx.tsOrNull(updatedAt),
  };

  Map<String, dynamic> toCreateMap() => {
    ...toMap(),
    'createdAt': FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
  };

  VenueModel copyWith({
    String? name,
    String? campus,
    String? description,
    int? capacity,
    String? type,
    List<String>? facilities,
    List<String>? photoUrls,
    double? lat,
    double? lng,
    String? address,
    String? phone,
    bool? isActive,
    bool? isUnderMaintenance,
  }) => VenueModel(
    id: id,
    name: name ?? this.name,
    searchName: name != null ? name.toLowerCase() : searchName,
    campus: campus ?? this.campus,
    description: description ?? this.description,
    capacity: capacity ?? this.capacity,
    type: type ?? this.type,
    facilities: facilities ?? this.facilities,
    photoUrls: photoUrls ?? this.photoUrls,
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    address: address ?? this.address,
    phone: phone ?? this.phone,
    isActive: isActive ?? this.isActive,
    isUnderMaintenance: isUnderMaintenance ?? this.isUnderMaintenance,
    createdBy: createdBy,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  @override
  List<Object?> get props => [
    id,
    name,
    searchName,
    campus,
    description,
    capacity,
    type,
    facilities,
    photoUrls,
    lat,
    lng,
    address,
    phone,
    isActive,
    isUnderMaintenance,
    createdBy,
    createdAt,
    updatedAt,
  ];
}
