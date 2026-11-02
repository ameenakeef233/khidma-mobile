abstract final class FareService {
  static const baseFare = 3.00;
  static const perKmRate = 1.20;
  static const minimumFare = 5.00;

  static double estimate(double distanceKm) {
    final calculatedFare = baseFare + (distanceKm * perKmRate);
    final finalFare = calculatedFare < minimumFare
        ? minimumFare
        : calculatedFare;
    return double.parse(finalFare.toStringAsFixed(2));
  }

    /// Carpool: jumlah tambang kenderaan ikut formula solo
  static double carpoolTotal(double distanceKm) => estimate(distanceKm);

  /// Carpool: harga per seat = jumlah / bilangan seat
  static double carpoolPerSeat(double distanceKm, int totalSeats) {
    final seats = totalSeats < 1 ? 1 : totalSeats;
    return double.parse((estimate(distanceKm) / seats).toStringAsFixed(2));
  }
}
