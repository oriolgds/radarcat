import '../../domain/entities/app_entities.dart';

class CataloniaCity {
  final String name;
  final String comarca;
  final String province;
  final double lat;
  final double lon;

  const CataloniaCity({
    required this.name,
    required this.comarca,
    required this.province,
    required this.lat,
    required this.lon,
  });

  String get displayName => '$name, $comarca ($province)';

  SearchLocation toSearchLocation() {
    return SearchLocation(
      displayName: displayName,
      shortName: name,
      lat: lat,
      lon: lon,
      boundingBox: [
        lat - 0.03,
        lat + 0.03,
        lon - 0.04,
        lon + 0.04,
      ],
    );
  }
}

class CataloniaCitiesDataSource {
  static const List<CataloniaCity> cities = [
    // Capital cities & Major Urban Centers
    CataloniaCity(name: 'Barcelona', comarca: 'Barcelonès', province: 'Barcelona', lat: 41.3851, lon: 2.1734),
    CataloniaCity(name: "L'Hospitalet de Llobregat", comarca: 'Barcelonès', province: 'Barcelona', lat: 41.3597, lon: 2.0997),
    CataloniaCity(name: 'Badalona', comarca: 'Barcelonès', province: 'Barcelona', lat: 41.4500, lon: 2.2474),
    CataloniaCity(name: 'Terrassa', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.5632, lon: 2.0090),
    CataloniaCity(name: 'Sabadell', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.5433, lon: 2.1094),
    CataloniaCity(name: 'Lleida', comarca: 'Segrià', province: 'Lleida', lat: 41.6176, lon: 0.6200),
    CataloniaCity(name: 'Tarragona', comarca: 'Tarragonès', province: 'Tarragona', lat: 41.1189, lon: 1.2445),
    CataloniaCity(name: 'Mataró', comarca: 'Maresme', province: 'Barcelona', lat: 41.5421, lon: 2.4445),
    CataloniaCity(name: 'Santa Coloma de Gramenet', comarca: 'Barcelonès', province: 'Barcelona', lat: 41.4515, lon: 2.2081),
    CataloniaCity(name: 'Reus', comarca: 'Baix Camp', province: 'Tarragona', lat: 41.1561, lon: 1.1069),
    CataloniaCity(name: 'Girona', comarca: 'Gironès', province: 'Girona', lat: 41.9794, lon: 2.8214),
    CataloniaCity(name: 'Sant Cugat del Vallès', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.4723, lon: 2.0863),
    CataloniaCity(name: 'Cornellà de Llobregat', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.3575, lon: 2.0722),
    CataloniaCity(name: 'Sant Boi de Llobregat', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.3461, lon: 2.0345),
    CataloniaCity(name: 'Rubí', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.4934, lon: 2.0326),
    CataloniaCity(name: 'Manresa', comarca: 'Bages', province: 'Barcelona', lat: 41.7282, lon: 1.8266),
    CataloniaCity(name: 'Vilanova i la Geltrú', comarca: 'Garraf', province: 'Barcelona', lat: 41.2241, lon: 1.7256),
    CataloniaCity(name: 'Castelldefels', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.2800, lon: 1.9764),
    CataloniaCity(name: 'Viladecans', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.3153, lon: 2.0194),
    CataloniaCity(name: 'El Prat de Llobregat', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.3275, lon: 2.0947),
    CataloniaCity(name: 'Granollers', comarca: 'Vallès Oriental', province: 'Barcelona', lat: 41.6079, lon: 2.2876),
    CataloniaCity(name: 'Cerdanyola del Vallès', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.4912, lon: 2.1408),
    CataloniaCity(name: 'Mollet del Vallès', comarca: 'Vallès Oriental', province: 'Barcelona', lat: 41.5414, lon: 2.2125),
    CataloniaCity(name: 'Vic', comarca: 'Osona', province: 'Barcelona', lat: 41.9304, lon: 2.2549),
    CataloniaCity(name: 'Figueres', comarca: 'Alt Empordà', province: 'Girona', lat: 42.2665, lon: 2.9616),
    CataloniaCity(name: 'Gavà', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.3060, lon: 2.0016),
    CataloniaCity(name: 'Esplugues de Llobregat', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.3768, lon: 2.0864),
    CataloniaCity(name: 'Sant Feliu de Llobregat', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.3840, lon: 2.0504),
    CataloniaCity(name: 'Igualada', comarca: 'Anoia', province: 'Barcelona', lat: 41.5819, lon: 1.6172),
    CataloniaCity(name: 'Blanes', comarca: 'Selva', province: 'Girona', lat: 41.6749, lon: 2.7904),
    CataloniaCity(name: 'Ripollet', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.4975, lon: 2.1561),
    CataloniaCity(name: 'El Vendrell', comarca: 'Baix Penedès', province: 'Tarragona', lat: 41.2201, lon: 1.5352),
    CataloniaCity(name: 'Lloret de Mar', comarca: 'Selva', province: 'Girona', lat: 41.6999, lon: 2.8457),
    CataloniaCity(name: 'Tortosa', comarca: 'Baix Ebre', province: 'Tarragona', lat: 40.8125, lon: 0.5216),
    CataloniaCity(name: 'Olot', comarca: 'Garrotxa', province: 'Girona', lat: 42.1810, lon: 2.4901),
    CataloniaCity(name: 'Cambrils', comarca: 'Baix Camp', province: 'Tarragona', lat: 41.0748, lon: 1.0584),
    CataloniaCity(name: 'Sant Adrià de Besòs', comarca: 'Barcelonès', province: 'Barcelona', lat: 41.4307, lon: 2.2185),
    CataloniaCity(name: 'Montcada i Reixac', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.4887, lon: 2.1878),
    CataloniaCity(name: 'Barberà del Vallès', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.5161, lon: 2.1256),
    CataloniaCity(name: 'Sant Pere de Ribes', comarca: 'Garraf', province: 'Barcelona', lat: 41.2612, lon: 1.7725),
    CataloniaCity(name: 'Salt', comarca: 'Gironès', province: 'Girona', lat: 41.9754, lon: 2.7909),
    CataloniaCity(name: 'Sitges', comarca: 'Garraf', province: 'Barcelona', lat: 41.2372, lon: 1.8059),
    CataloniaCity(name: 'Salou', comarca: 'Tarragonès', province: 'Tarragona', lat: 41.0766, lon: 1.1416),
    CataloniaCity(name: 'Calafell', comarca: 'Baix Penedès', province: 'Tarragona', lat: 41.2003, lon: 1.5684),
    CataloniaCity(name: 'Martorell', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.4746, lon: 1.9299),
    CataloniaCity(name: 'Premià de Mar', comarca: 'Maresme', province: 'Barcelona', lat: 41.4917, lon: 2.3644),
    CataloniaCity(name: 'Pineda de Mar', comarca: 'Maresme', province: 'Barcelona', lat: 41.6267, lon: 2.6894),
    CataloniaCity(name: 'Sant Vicenç dels Horts', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.3933, lon: 2.0125),
    CataloniaCity(name: 'Sant Andreu de la Barca', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.4475, lon: 1.9708),
    CataloniaCity(name: 'Amposta', comarca: 'Montsià', province: 'Tarragona', lat: 40.7126, lon: 0.5814),
    CataloniaCity(name: 'Banyoles', comarca: 'Pla de l\'Estany', province: 'Girona', lat: 42.1190, lon: 2.7661),
    CataloniaCity(name: 'Berga', comarca: 'Berguedà', province: 'Barcelona', lat: 42.1042, lon: 1.8463),
    CataloniaCity(name: 'La Seu d\'Urgell', comarca: 'Alt Urgell', province: 'Lleida', lat: 42.3579, lon: 1.4608),
    CataloniaCity(name: 'Tremp', comarca: 'Pallars Jussà', province: 'Lleida', lat: 42.1672, lon: 0.8947),
    CataloniaCity(name: 'Sort', comarca: 'Pallars Sobirà', province: 'Lleida', lat: 42.4116, lon: 1.1293),
    CataloniaCity(name: 'El Pont de Suert', comarca: 'Alta Ribagorça', province: 'Lleida', lat: 42.4089, lon: 0.7414),
    CataloniaCity(name: 'Vielha e Mijaran', comarca: 'Val d\'Aran', province: 'Lleida', lat: 42.7028, lon: 0.7944),
    CataloniaCity(name: 'Puigcerdà', comarca: 'Cerdanya', province: 'Girona', lat: 42.4316, lon: 1.9272),
    CataloniaCity(name: 'Ripoll', comarca: 'Ripollès', province: 'Girona', lat: 42.1997, lon: 2.1906),
    CataloniaCity(name: 'Falset', comarca: 'Priorat', province: 'Tarragona', lat: 41.1456, lon: 0.8200),
    CataloniaCity(name: 'Gandesa', comarca: 'Terra Alta', province: 'Tarragona', lat: 41.0528, lon: 0.4394),
    CataloniaCity(name: 'Móra d\'Ebre', comarca: 'Ribera d\'Ebre', province: 'Tarragona', lat: 41.0917, lon: 0.6417),
    CataloniaCity(name: 'Montblanc', comarca: 'Conca de Barberà', province: 'Tarragona', lat: 41.3761, lon: 1.1611),
    CataloniaCity(name: 'Valls', comarca: 'Alt Camp', province: 'Tarragona', lat: 41.2861, lon: 1.2503),
    CataloniaCity(name: 'Solsona', comarca: 'Solsonès', province: 'Lleida', lat: 41.9942, lon: 1.5172),
    CataloniaCity(name: 'Mollerussa', comarca: 'Pla d\'Urgell', province: 'Lleida', lat: 41.6311, lon: 0.8944),
    CataloniaCity(name: 'Cervera', comarca: 'Segarra', province: 'Lleida', lat: 41.6719, lon: 1.2725),
    CataloniaCity(name: 'Tàrrega', comarca: 'Urgell', province: 'Lleida', lat: 41.6467, lon: 1.1397),
    CataloniaCity(name: 'Balaguer', comarca: 'Noguera', province: 'Lleida', lat: 41.7911, lon: 0.8056),
    CataloniaCity(name: 'Les Borges Blanques', comarca: 'Garrigues', province: 'Lleida', lat: 41.5206, lon: 0.8686),

    // Coastal Towns & Notable Municipalities
    CataloniaCity(name: 'Roses', comarca: 'Alt Empordà', province: 'Girona', lat: 42.2632, lon: 3.1764),
    CataloniaCity(name: 'Cadaqués', comarca: 'Alt Empordà', province: 'Girona', lat: 42.2889, lon: 3.2778),
    CataloniaCity(name: 'L\'Escala', comarca: 'Alt Empordà', province: 'Girona', lat: 42.1264, lon: 3.1331),
    CataloniaCity(name: 'Palafrugell', comarca: 'Baix Empordà', province: 'Girona', lat: 41.9172, lon: 3.1636),
    CataloniaCity(name: 'Palamós', comarca: 'Baix Empordà', province: 'Girona', lat: 41.8508, lon: 3.1294),
    CataloniaCity(name: 'Sant Feliu de Guíxols', comarca: 'Baix Empordà', province: 'Girona', lat: 41.7825, lon: 3.0306),
    CataloniaCity(name: 'Torroella de Montgrí', comarca: 'Baix Empordà', province: 'Girona', lat: 42.0417, lon: 3.1278),
    CataloniaCity(name: 'La Bisbal d\'Empordà', comarca: 'Baix Empordà', province: 'Girona', lat: 41.9594, lon: 3.0381),
    CataloniaCity(name: 'Begur', comarca: 'Baix Empordà', province: 'Girona', lat: 41.9542, lon: 3.2081),
    CataloniaCity(name: 'Castell-Platja d\'Aro', comarca: 'Baix Empordà', province: 'Girona', lat: 41.8175, lon: 3.0672),
    CataloniaCity(name: 'Tossa de Mar', comarca: 'Selva', province: 'Girona', lat: 41.7225, lon: 2.9303),
    CataloniaCity(name: 'Santa Coloma de Farners', comarca: 'Selva', province: 'Girona', lat: 41.8647, lon: 2.6644),
    CataloniaCity(name: 'Calella', comarca: 'Maresme', province: 'Barcelona', lat: 41.6167, lon: 2.6603),
    CataloniaCity(name: 'Malgrat de Mar', comarca: 'Maresme', province: 'Barcelona', lat: 41.6467, lon: 2.7428),
    CataloniaCity(name: 'Arenys de Mar', comarca: 'Maresme', province: 'Barcelona', lat: 41.5808, lon: 2.3814),
    CataloniaCity(name: 'Canet de Mar', comarca: 'Maresme', province: 'Barcelona', lat: 41.5908, lon: 2.5806),
    CataloniaCity(name: 'El Masnou', comarca: 'Maresme', province: 'Barcelona', lat: 41.4828, lon: 2.3164),
    CataloniaCity(name: 'Vilassar de Mar', comarca: 'Maresme', province: 'Barcelona', lat: 41.5039, lon: 2.3922),
    CataloniaCity(name: 'Montgat', comarca: 'Maresme', province: 'Barcelona', lat: 41.4681, lon: 2.2797),
    CataloniaCity(name: 'Alella', comarca: 'Maresme', province: 'Barcelona', lat: 41.4939, lon: 2.2961),
    CataloniaCity(name: 'Sant Pol de Mar', comarca: 'Maresme', province: 'Barcelona', lat: 41.6025, lon: 2.6219),
    CataloniaCity(name: 'Tiana', comarca: 'Maresme', province: 'Barcelona', lat: 41.4831, lon: 2.2689),

    // Vallès & Central Catalonia
    CataloniaCity(name: 'Sant Quirze del Vallès', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.5317, lon: 2.0817),
    CataloniaCity(name: 'Castellar del Vallès', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.6183, lon: 2.0886),
    CataloniaCity(name: 'Santa Perpètua de Mogoda', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.5342, lon: 2.1814),
    CataloniaCity(name: 'Palau-solità i Plegamans', comarca: 'Vallès Occidental', province: 'Barcelona', lat: 41.5864, lon: 2.1789),
    CataloniaCity(name: 'La Garriga', comarca: 'Vallès Oriental', province: 'Barcelona', lat: 41.6842, lon: 2.2847),
    CataloniaCity(name: 'Cardedeu', comarca: 'Vallès Oriental', province: 'Barcelona', lat: 41.6397, lon: 2.3589),
    CataloniaCity(name: 'Sant Celoni', comarca: 'Vallès Oriental', province: 'Barcelona', lat: 41.6908, lon: 2.4936),
    CataloniaCity(name: 'Caldes de Montbui', comarca: 'Vallès Oriental', province: 'Barcelona', lat: 41.6331, lon: 2.1642),
    CataloniaCity(name: 'Les Franqueses del Vallès', comarca: 'Vallès Oriental', province: 'Barcelona', lat: 41.6381, lon: 2.2975),
    CataloniaCity(name: 'Lliçà d\'Amunt', comarca: 'Vallès Oriental', province: 'Barcelona', lat: 41.6094, lon: 2.2356),
    CataloniaCity(name: 'Sant Sadurní d\'Anoia', comarca: 'Alt Penedès', province: 'Barcelona', lat: 41.4250, lon: 1.7853),
    CataloniaCity(name: 'Vilafranca del Penedès', comarca: 'Alt Penedès', province: 'Barcelona', lat: 41.3461, lon: 1.6989),
    CataloniaCity(name: 'Sant Just Desvern', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.3831, lon: 2.0744),
    CataloniaCity(name: 'Sant Joan Despí', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.3683, lon: 2.0578),
    CataloniaCity(name: 'Molins de Rei', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.4139, lon: 2.0189),
    CataloniaCity(name: 'Olesa de Montserrat', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.5447, lon: 1.8931),
    CataloniaCity(name: 'Esparreguera', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.5381, lon: 1.8711),
    CataloniaCity(name: 'Abrera', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.5175, lon: 1.9025),
    CataloniaCity(name: 'Pallejà', comarca: 'Baix Llobregat', province: 'Barcelona', lat: 41.4239, lon: 2.0003),
    CataloniaCity(name: 'Sant Andreu de Llavaneres', comarca: 'Maresme', province: 'Barcelona', lat: 41.5739, lon: 2.4839),
    CataloniaCity(name: 'Argentona', comarca: 'Maresme', province: 'Barcelona', lat: 41.5544, lon: 2.4019),

    // Central & Mountain Municipalities
    CataloniaCity(name: 'Cardona', comarca: 'Bages', province: 'Barcelona', lat: 41.9136, lon: 1.6800),
    CataloniaCity(name: 'Sallent', comarca: 'Bages', province: 'Barcelona', lat: 41.8250, lon: 1.8953),
    CataloniaCity(name: 'Santpedor', comarca: 'Bages', province: 'Barcelona', lat: 41.7836, lon: 1.8383),
    CataloniaCity(name: 'Sant Fruitós de Bages', comarca: 'Bages', province: 'Barcelona', lat: 41.7511, lon: 1.8717),
    CataloniaCity(name: 'Navarcles', comarca: 'Bages', province: 'Barcelona', lat: 41.7525, lon: 1.9039),
    CataloniaCity(name: 'Moià', comarca: 'Moianès', province: 'Barcelona', lat: 41.8122, lon: 2.0964),
    CataloniaCity(name: 'Castellterçol', comarca: 'Moianès', province: 'Barcelona', lat: 41.7514, lon: 2.1206),
    CataloniaCity(name: 'Tona', comarca: 'Osona', province: 'Barcelona', lat: 41.8506, lon: 2.2278),
    CataloniaCity(name: 'Manlleu', comarca: 'Osona', province: 'Barcelona', lat: 42.0000, lon: 2.2842),
    CataloniaCity(name: 'Torelló', comarca: 'Osona', province: 'Barcelona', lat: 42.0483, lon: 2.2625),
    CataloniaCity(name: 'Centelles', comarca: 'Osona', province: 'Barcelona', lat: 41.7972, lon: 2.2197),
    CataloniaCity(name: 'Taradell', comarca: 'Osona', province: 'Barcelona', lat: 41.8744, lon: 2.2858),
    CataloniaCity(name: 'Roda de Ter', comarca: 'Osona', province: 'Barcelona', lat: 41.9806, lon: 2.3089),
    CataloniaCity(name: 'Gironella', comarca: 'Berguedà', province: 'Barcelona', lat: 42.0336, lon: 1.8817),
    CataloniaCity(name: 'Bagà', comarca: 'Berguedà', province: 'Barcelona', lat: 42.2522, lon: 1.8617),
    CataloniaCity(name: 'Puig-reig', comarca: 'Berguedà', province: 'Barcelona', lat: 41.9708, lon: 1.8803),
    CataloniaCity(name: 'Campdevànol', comarca: 'Ripollès', province: 'Girona', lat: 42.2247, lon: 2.1672),
    CataloniaCity(name: 'Camprodon', comarca: 'Ripollès', province: 'Girona', lat: 42.3131, lon: 2.3664),
    CataloniaCity(name: 'Ribes de Freser', comarca: 'Ripollès', province: 'Girona', lat: 42.3061, lon: 2.1672),
    CataloniaCity(name: 'Sant Joan de les Abadesses', comarca: 'Ripollès', province: 'Girona', lat: 42.2344, lon: 2.2847),
    CataloniaCity(name: 'Besalú', comarca: 'Garrotxa', province: 'Girona', lat: 42.1994, lon: 2.6989),
    CataloniaCity(name: 'Santa Pau', comarca: 'Garrotxa', province: 'Girona', lat: 42.1444, lon: 2.5694),
    CataloniaCity(name: 'Castellfollit de la Roca', comarca: 'Garrotxa', province: 'Girona', lat: 42.2208, lon: 2.5539),
    CataloniaCity(name: 'La Jonquera', comarca: 'Alt Empordà', province: 'Girona', lat: 42.4186, lon: 2.8753),
    CataloniaCity(name: 'Llançà', comarca: 'Alt Empordà', province: 'Girona', lat: 42.3639, lon: 3.1517),
    CataloniaCity(name: 'Portbou', comarca: 'Alt Empordà', province: 'Girona', lat: 42.4278, lon: 3.1583),
    CataloniaCity(name: 'Castelló d\'Empúries', comarca: 'Alt Empordà', province: 'Girona', lat: 42.2592, lon: 3.0758),
    CataloniaCity(name: 'Empuriabrava', comarca: 'Alt Empordà', province: 'Girona', lat: 42.2475, lon: 3.1239),
    CataloniaCity(name: 'Anglès', comarca: 'Selva', province: 'Girona', lat: 41.9567, lon: 2.6406),
    CataloniaCity(name: 'Arbúcies', comarca: 'Selva', province: 'Girona', lat: 41.8164, lon: 2.5133),
    CataloniaCity(name: 'Cassà de la Selva', comarca: 'Gironès', province: 'Girona', lat: 41.8872, lon: 2.8744),
    CataloniaCity(name: 'Llagostera', comarca: 'Gironès', province: 'Girona', lat: 41.8267, lon: 2.8944),
    CataloniaCity(name: 'Sarrià de Ter', comarca: 'Gironès', province: 'Girona', lat: 42.0153, lon: 2.8258),
    CataloniaCity(name: 'Sant Gregori', comarca: 'Gironès', province: 'Girona', lat: 41.9903, lon: 2.7608),

    // Pyrenees & Val d'Aran
    CataloniaCity(name: 'Bellver de Cerdanya', comarca: 'Cerdanya', province: 'Lleida', lat: 42.3703, lon: 1.7758),
    CataloniaCity(name: 'Llívia', comarca: 'Cerdanya', province: 'Girona', lat: 42.4644, lon: 1.9806),
    CataloniaCity(name: 'Alp', comarca: 'Cerdanya', province: 'Girona', lat: 42.3736, lon: 1.9328),
    CataloniaCity(name: 'Organyà', comarca: 'Alt Urgell', province: 'Lleida', lat: 42.2106, lon: 1.3283),
    CataloniaCity(name: 'Oliana', comarca: 'Alt Urgell', province: 'Lleida', lat: 42.0683, lon: 1.3142),
    CataloniaCity(name: 'Esterri d\'Àneu', comarca: 'Pallars Sobirà', province: 'Lleida', lat: 42.6281, lon: 1.1239),
    CataloniaCity(name: 'Rialp', comarca: 'Pallars Sobirà', province: 'Lleida', lat: 42.4439, lon: 1.1342),
    CataloniaCity(name: 'Llavorsí', comarca: 'Pallars Sobirà', province: 'Lleida', lat: 42.4958, lon: 1.2108),
    CataloniaCity(name: 'La Pobla de Segur', comarca: 'Pallars Jussà', province: 'Lleida', lat: 42.2472, lon: 0.9678),
    CataloniaCity(name: 'Isona', comarca: 'Pallars Jussà', province: 'Lleida', lat: 42.1178, lon: 1.0456),
    CataloniaCity(name: 'Arties', comarca: 'Val d\'Aran', province: 'Lleida', lat: 42.6997, lon: 0.8717),
    CataloniaCity(name: 'Bossòst', comarca: 'Val d\'Aran', province: 'Lleida', lat: 42.7861, lon: 0.6922),
    CataloniaCity(name: 'Les', comarca: 'Val d\'Aran', province: 'Lleida', lat: 42.8136, lon: 0.7103),
    CataloniaCity(name: 'Salardú', comarca: 'Val d\'Aran', province: 'Lleida', lat: 42.7075, lon: 0.9028),
    CataloniaCity(name: 'Vilaller', comarca: 'Alta Ribagorça', province: 'Lleida', lat: 42.4764, lon: 0.7167),
    CataloniaCity(name: 'Boí', comarca: 'Alta Ribagorça', province: 'Lleida', lat: 42.5217, lon: 0.8336),
    CataloniaCity(name: 'Taüll', comarca: 'Alta Ribagorça', province: 'Lleida', lat: 42.5186, lon: 0.8500),

    // Western Catalonia (Ponent / Terres de Lleida)
    CataloniaCity(name: 'Alcarràs', comarca: 'Segrià', province: 'Lleida', lat: 41.5647, lon: 0.5239),
    CataloniaCity(name: 'Almacelles', comarca: 'Segrià', province: 'Lleida', lat: 41.7317, lon: 0.4372),
    CataloniaCity(name: 'Alpicat', comarca: 'Segrià', province: 'Lleida', lat: 41.6681, lon: 0.5564),
    CataloniaCity(name: 'Torrefarrera', comarca: 'Segrià', province: 'Lleida', lat: 41.6744, lon: 0.6094),
    CataloniaCity(name: 'Artesa de Segre', comarca: 'Noguera', province: 'Lleida', lat: 41.8950, lon: 1.0458),
    CataloniaCity(name: 'Ponts', comarca: 'Noguera', province: 'Lleida', lat: 41.9161, lon: 1.1856),
    CataloniaCity(name: 'Agramunt', comarca: 'Urgell', province: 'Lleida', lat: 41.7867, lon: 1.0983),
    CataloniaCity(name: 'Bellpuig', comarca: 'Urgell', province: 'Lleida', lat: 41.6256, lon: 1.0117),
    CataloniaCity(name: 'Guissona', comarca: 'Segarra', province: 'Lleida', lat: 41.7850, lon: 1.2889),
    CataloniaCity(name: 'Linyola', comarca: 'Pla d\'Urgell', province: 'Lleida', lat: 41.7117, lon: 0.9056),
    CataloniaCity(name: 'Torregrossa', comarca: 'Pla d\'Urgell', province: 'Lleida', lat: 41.5819, lon: 0.8325),
    CataloniaCity(name: 'Juneda', comarca: 'Garrigues', province: 'Lleida', lat: 41.5489, lon: 0.8247),
    CataloniaCity(name: 'Arbeca', comarca: 'Garrigues', province: 'Lleida', lat: 41.5414, lon: 0.9231),

    // Southern Catalonia (Camp de Tarragona, Penedès & Terres de l\'Ebre)
    CataloniaCity(name: 'Vila-seca', comarca: 'Tarragonès', province: 'Tarragona', lat: 41.1111, lon: 1.1472),
    CataloniaCity(name: 'Torredembarra', comarca: 'Tarragonès', province: 'Tarragona', lat: 41.1458, lon: 1.3975),
    CataloniaCity(name: 'Constantí', comarca: 'Tarragonès', province: 'Tarragona', lat: 41.1539, lon: 1.2139),
    CataloniaCity(name: 'Roda de Berà', comarca: 'Tarragonès', province: 'Tarragona', lat: 41.1858, lon: 1.4556),
    CataloniaCity(name: 'Altafulla', comarca: 'Tarragonès', province: 'Tarragona', lat: 41.1425, lon: 1.3764),
    CataloniaCity(name: 'Mont-roig del Camp', comarca: 'Baix Camp', province: 'Tarragona', lat: 41.0886, lon: 0.9592),
    CataloniaCity(name: 'Miami Platja', comarca: 'Baix Camp', province: 'Tarragona', lat: 41.0189, lon: 0.9536),
    CataloniaCity(name: 'Riudoms', comarca: 'Baix Camp', province: 'Tarragona', lat: 41.1367, lon: 1.0531),
    CataloniaCity(name: 'La Selva del Camp', comarca: 'Baix Camp', province: 'Tarragona', lat: 41.2144, lon: 1.1378),
    CataloniaCity(name: 'Cunit', comarca: 'Baix Penedès', province: 'Tarragona', lat: 41.1975, lon: 1.6342),
    CataloniaCity(name: 'L\'Arboç', comarca: 'Baix Penedès', province: 'Tarragona', lat: 41.1939, lon: 1.6044),
    CataloniaCity(name: 'Alcover', comarca: 'Alt Camp', province: 'Tarragona', lat: 41.2619, lon: 1.1706),
    CataloniaCity(name: 'L\'Espluga de Francolí', comarca: 'Conca de Barberà', province: 'Tarragona', lat: 41.3975, lon: 1.1039),
    CataloniaCity(name: 'Santa Coloma de Queralt', comarca: 'Conca de Barberà', province: 'Tarragona', lat: 41.5317, lon: 1.3833),
    CataloniaCity(name: 'Cornudella de Montsant', comarca: 'Priorat', province: 'Tarragona', lat: 41.2647, lon: 0.9056),
    CataloniaCity(name: 'Gratallops', comarca: 'Priorat', province: 'Tarragona', lat: 41.1931, lon: 0.7761),
    CataloniaCity(name: 'Flix', comarca: 'Ribera d\'Ebre', province: 'Tarragona', lat: 41.2319, lon: 0.5500),
    CataloniaCity(name: 'Riba-roja d\'Ebre', comarca: 'Ribera d\'Ebre', province: 'Tarragona', lat: 41.2508, lon: 0.4856),
    CataloniaCity(name: 'Móra la Nova', comarca: 'Ribera d\'Ebre', province: 'Tarragona', lat: 41.1008, lon: 0.6508),
    CataloniaCity(name: 'Tivenys', comarca: 'Baix Ebre', province: 'Tarragona', lat: 40.9083, lon: 0.5125),
    CataloniaCity(name: 'Roquetes', comarca: 'Baix Ebre', province: 'Tarragona', lat: 40.8208, lon: 0.5028),
    CataloniaCity(name: 'L\'Ametlla de Mar', comarca: 'Baix Ebre', province: 'Tarragona', lat: 40.8844, lon: 0.8031),
    CataloniaCity(name: 'L\'Ampolla', comarca: 'Baix Ebre', province: 'Tarragona', lat: 40.8136, lon: 0.7092),
    CataloniaCity(name: 'Deltebre', comarca: 'Baix Ebre', province: 'Tarragona', lat: 40.7222, lon: 0.7028),
    CataloniaCity(name: 'Sant Carles de la Ràpita (La Ràpita)', comarca: 'Montsià', province: 'Tarragona', lat: 40.6194, lon: 0.5936),
    CataloniaCity(name: 'Alcanar', comarca: 'Montsià', province: 'Tarragona', lat: 40.5425, lon: 0.4808),
    CataloniaCity(name: 'Ulldecona', comarca: 'Montsià', province: 'Tarragona', lat: 40.5983, lon: 0.4481),
    CataloniaCity(name: 'Sant Jaume d\'Enveja', comarca: 'Montsià', province: 'Tarragona', lat: 40.7061, lon: 0.7183),
    CataloniaCity(name: 'Santa Bàrbara', comarca: 'Montsià', province: 'Tarragona', lat: 40.7144, lon: 0.4939),
    CataloniaCity(name: 'Batea', comarca: 'Terra Alta', province: 'Tarragona', lat: 41.0944, lon: 0.3117),
    CataloniaCity(name: 'Horta de Sant Joan', comarca: 'Terra Alta', province: 'Tarragona', lat: 40.9547, lon: 0.3158),
  ];

  static String _normalize(String input) {
    return input
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâãäå]'), 'a')
        .replaceAll(RegExp(r'[èéêë]'), 'e')
        .replaceAll(RegExp(r'[ìíîï]'), 'i')
        .replaceAll(RegExp(r'[òóôõö]'), 'o')
        .replaceAll(RegExp(r'[ùúûü]'), 'u')
        .replaceAll(RegExp(r'[ç]'), 'c')
        .replaceAll(RegExp(r"[-\s'.]"), '');
  }

  /// Searches strictly within Catalonia cities.
  /// Matches name, comarca, and alternative spellings with zero network latency.
  static List<SearchLocation> searchCities(String query, {int limit = 8}) {
    final cleanQuery = _normalize(query.trim());
    if (cleanQuery.length < 2) return [];

    final exactPrefixMatches = <CataloniaCity>[];
    final containsMatches = <CataloniaCity>[];
    final comarcaMatches = <CataloniaCity>[];

    for (final city in cities) {
      final normName = _normalize(city.name);
      final normComarca = _normalize(city.comarca);

      if (normName.startsWith(cleanQuery)) {
        exactPrefixMatches.add(city);
      } else if (normName.contains(cleanQuery)) {
        containsMatches.add(city);
      } else if (normComarca.contains(cleanQuery)) {
        comarcaMatches.add(city);
      }
    }

    final combined = [
      ...exactPrefixMatches,
      ...containsMatches,
      ...comarcaMatches,
    ].take(limit).map((c) => c.toSearchLocation()).toList();

    return combined;
  }

  /// Finds the geographically nearest Catalonia municipality to a GPS coordinate.
  static CataloniaCity findNearest(double lat, double lon) {
    CataloniaCity nearest = cities.first;
    double minDistanceSq = double.infinity;
    // Cosine of average Catalonia latitude (~41.7°) for longitude scaling
    const cosLat = 0.7466;

    for (final city in cities) {
      final dLat = city.lat - lat;
      final dLon = (city.lon - lon) * cosLat;
      final distSq = dLat * dLat + dLon * dLon;
      if (distSq < minDistanceSq) {
        minDistanceSq = distSq;
        nearest = city;
      }
    }
    return nearest;
  }
}
