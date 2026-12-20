import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:unievent_360/features/maps/logic/map_logic.dart';

void main() {
  test('PlaceKind from OSM tags', () {
    expect(PlaceKind.fromOsm('amenity', 'university'), PlaceKind.campus);
    expect(PlaceKind.fromOsm('amenity', 'library'), PlaceKind.education);
    expect(PlaceKind.fromOsm('amenity', 'place_of_worship'), PlaceKind.worship);
    expect(PlaceKind.fromOsm('amenity', 'fast_food'), PlaceKind.food);
    expect(PlaceKind.fromOsm('amenity', 'pharmacy'), PlaceKind.health);
    expect(PlaceKind.fromOsm('shop', 'mobile_phone'), PlaceKind.shop);
    expect(PlaceKind.fromOsm('office', 'company'), PlaceKind.office);
    expect(PlaceKind.fromOsm('highway', 'bus_stop'), PlaceKind.transport);
    expect(PlaceKind.fromOsm('highway', 'primary'), PlaceKind.other);
    expect(PlaceKind.parse('bank'), PlaceKind.bank);
    expect(PlaceKind.parse('nope'), PlaceKind.other);
  });

  test('PlaceResult json round trip; bad json → null', () {
    const p = PlaceResult(
      name: 'Main Cafe',
      address: 'University Road',
      point: LatLng(29.3773, 71.7570),
      kind: PlaceKind.food,
    );
    final back = PlaceResult.fromJson(p.toJson())!;
    expect(back.name, 'Main Cafe');
    expect(back.address, 'University Road');
    expect(back.point, p.point);
    expect(back.kind, PlaceKind.food);
    expect(PlaceResult.fromJson({'n': 'x'}), isNull);
    expect(PlaceResult.fromJson('x'), isNull);
  });

  test('sameAs: same spot, or same name close by', () {
    const a = PlaceResult(
      name: 'Cafe',
      address: '',
      point: LatLng(29.38, 71.76),
    );
    const near = PlaceResult(
      name: 'Other',
      address: '',
      point: LatLng(29.38005, 71.76),
    );
    const sameName = PlaceResult(
      name: ' cafe ',
      address: '',
      point: LatLng(29.3809, 71.76),
    );
    const far = PlaceResult(
      name: 'Cafe',
      address: '',
      point: LatLng(29.39, 71.76),
    );
    expect(a.sameAs(near), isTrue);
    expect(a.sameAs(sameName), isTrue);
    expect(a.sameAs(far), isFalse);
  });

  test('CampusPlaces.match needs every word', () {
    expect(CampusPlaces.match('iub campus'), hasLength(4));
    expect(CampusPlaces.match('abbasia').single.name, 'IUB Abbasia Campus');
    expect(CampusPlaces.match('ucet engineering'), hasLength(1));
    expect(CampusPlaces.match('cafe'), isEmpty);
    expect(CampusPlaces.match('  '), isEmpty);
  });

  test('GeoParse reads typed coordinates and map links', () {
    expect(
      GeoParse.coordinates('29.3790, 71.7647'),
      const LatLng(29.3790, 71.7647),
    );
    expect(
      GeoParse.coordinates(
        'https://www.google.com/maps/@29.39561,71.68362,17z',
      ),
      const LatLng(29.39561, 71.68362),
    );
    expect(GeoParse.coordinates('Room 12, 3rd floor'), isNull);
    expect(GeoParse.coordinates('95.123, 71.123'), isNull);
    expect(
      GeoParse.format(const LatLng(29.379, 71.7647)),
      '29.37900, 71.76470',
    );
  });

  test('MapFormat.compact', () {
    expect(MapFormat.compact(0.35), '350 m');
    expect(MapFormat.compact(2.44), '2.4 km');
    expect(MapFormat.compact(150), '150 km');
    expect(MapFormat.distance(0.35), '350 m away');
  });
}
