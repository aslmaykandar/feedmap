import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';

// Global Kontroller
final ValueNotifier<Locale> appLocale = ValueNotifier(const Locale('tr'));
final ValueNotifier<ThemeMode> appTheme = ValueNotifier(ThemeMode.light);
final GlobalKey<_MainNavigationPageState> mainNavKey = GlobalKey<_MainNavigationPageState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: "AIzaSyAZqjTAs7HSlOY3seu_P3jhB-mFBs3tuVg",
          appId: "1:808196938781:android:1e5df702ed381a45c4baf4",
          messagingSenderId: "808196938781",
          projectId: "feedmapflutter",
          storageBucket: "feedmapflutter.firebasestorage.app",
        ),
      );
    }
  } catch (e) {
    debugPrint("Firebase error: $e");
  }
  runApp(const FeedMapApp());
}

class FeedMapApp extends StatelessWidget {
  const FeedMapApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder2<Locale, ThemeMode>(
      first: appLocale,
      second: appTheme,
      builder: (context, locale, themeMode, child) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'FeedMap',
          locale: locale,
          themeMode: themeMode,
          theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.green), useMaterial3: true),
          darkTheme: ThemeData.dark(useMaterial3: true),
          home: const AuthWrapper(),
        );
      },
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.hasData) return MainNavigationPage(key: mainNavKey);
        return const LoginPage();
      },
    );
  }
}

// --- GİRİŞ VE KAYIT ---
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _usernameController = TextEditingController();
  final _fullNameController = TextEditingController();
  bool isLogin = true;

  Future<void> _handleAuth() async {
    try {
      if (isLogin) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );
      } else {
        UserCredential userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
        );
        await FirebaseFirestore.instance.collection('users').doc(userCredential.user!.uid).set({
          'fullName': _fullNameController.text.trim(),
          'username': _usernameController.text.trim().toLowerCase(),
          'email': _emailController.text.trim(),
          'notifRange': 1000.0,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEn = appLocale.value.languageCode == 'en';
    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(30.0),
        child: Column(
          children: [
            const SizedBox(height: 80),
            const Icon(Icons.pets, size: 80, color: Colors.green),
            Text(isLogin ? (isEn ? "Login" : "Giriş Yap") : (isEn ? "Register" : "Kayıt Ol"),
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.green)),
            const SizedBox(height: 30),
            if (!isLogin) ...[
              TextField(controller: _fullNameController, decoration: InputDecoration(labelText: isEn ? 'Full Name' : 'Ad Soyad', border: const OutlineInputBorder())),
              const SizedBox(height: 15),
              TextField(controller: _usernameController, decoration: InputDecoration(labelText: isEn ? 'Username' : 'Kullanıcı Adı', border: const OutlineInputBorder())),
              const SizedBox(height: 15),
            ],
            TextField(controller: _emailController, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
            const SizedBox(height: 15),
            TextField(controller: _passwordController, obscureText: true, decoration: InputDecoration(labelText: isEn ? 'Password' : 'Şifre', border: const OutlineInputBorder())),
            const SizedBox(height: 30),
            ElevatedButton(onPressed: _handleAuth, style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 50)), child: Text(isLogin ? (isEn ? "Login" : "Giriş") : (isEn ? "Sign Up" : "Kayıt Ol"))),
            TextButton(onPressed: () => setState(() => isLogin = !isLogin), child: Text(isLogin ? (isEn ? "No account? Register" : "Hesabınız yok mu? Kayıt Ol") : (isEn ? "Have account? Login" : "Zaten hesabınız var mı? Giriş Yap"))),
          ],
        ),
      ),
    );
  }
}

// --- ANA NAVİGASYON ---
class MainNavigationPage extends StatefulWidget {
  const MainNavigationPage( {super.key});
  @override
  State<MainNavigationPage> createState() => _MainNavigationPageState();
}

class _MainNavigationPageState extends State<MainNavigationPage> {
  final Set<Marker> _markers = {};
  GoogleMapController? _mapController;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  StreamSubscription? _notifSubscription;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _listenToPoints();
    _startNotificationListener();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _determinePosition();
      }
    });
  }

  @override
  void dispose() {
    _notifSubscription?.cancel();
    _searchController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _startNotificationListener() {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    if (currentUserId == null) return;

    _notifSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(currentUserId)
        .collection('notifications')
        .where('isRead', isEqualTo: false)
        .orderBy('timestamp', descending: true)
        .limit(1)
        .snapshots()
        .listen((snapshot) {
      if (snapshot.docs.isNotEmpty) {
        final data = snapshot.docs.first.data();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showTopBanner(data['message'] ?? "Yeni Güncelleme", data['lat'], data['lng'], snapshot.docs.first.id);
        });
      }
    });
  }

  void _showTopBanner(String msg, double? lat, double? lng, String docId) {
    if (!mounted) return;
    final isEn = appLocale.value.languageCode == 'en';
    double topPadding = 24.0;
    double screenHeight = 800.0;
    try {
      final mediaQuery = MediaQuery.of(context);
      topPadding = mediaQuery.padding.top;
      screenHeight = mediaQuery.size.height;
    } catch (e) {
      debugPrint("MediaQuery bağlam hatası: $e");
    }

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        margin: EdgeInsets.only(
          bottom: screenHeight - (topPadding + 110),
          left: 15,
          right: 15,
        ),
        backgroundColor: Colors.orange.shade900,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        action: SnackBarAction(
          label: isEn ? "GO" : "GİT",
          textColor: Colors.white,
          onPressed: () {
            FirebaseFirestore.instance.collection('users').doc(FirebaseAuth.instance.currentUser?.uid).collection('notifications').doc(docId).update({'isRead': true});
            if (lat != null && lng != null) goToLocation(lat, lng);
          },
        ),
      ),
    );
  }

  void _listenToPoints() {
    FirebaseFirestore.instance.collection('feeding_points').snapshots().listen((snapshot) {
      if (!mounted) return;
      setState(() {
        _markers.clear();
        for (var doc in snapshot.docs) {
          final data = doc.data();
          final String type = data['customType'] ?? data['type'] ?? 'Mama & Su';
          double markerColor;
          if (data['type'] == 'Sadece Su') markerColor = BitmapDescriptor.hueBlue;
          else if (data['type'] == 'Sadece Mama') markerColor = BitmapDescriptor.hueOrange;
          else if (data['type'] == 'ACİL DURUM') markerColor = BitmapDescriptor.hueRed;
          else markerColor = BitmapDescriptor.hueGreen;

          _markers.add(Marker(
            markerId: MarkerId(doc.id),
            position: LatLng(data['lat'], data['lng']),
            onTap: () => _showPointDetails(doc.id, data),
            icon: BitmapDescriptor.defaultMarkerWithHue(markerColor),
          ));
        }
      });
    });
  }

  Future<void> _launchMapsDirections(double lat, double lng) async {
    final Uri googleMapsUrl = Uri.parse("google.navigation:q=$lat,$lng&mode=d");
    final Uri appleMapsUrl = Uri.parse("https://maps.apple.com/?daddr=$lat,$lng");

    if (Platform.isAndroid) {
      if (await canLaunchUrl(googleMapsUrl)) {
        await launchUrl(googleMapsUrl);
      } else {
        final Uri webUrl = Uri.parse("https://maps.google.com/?q=$lat,$lng");
        await launchUrl(webUrl, mode: LaunchMode.externalApplication);
      }
    } else if (Platform.isIOS) {
      if (await canLaunchUrl(appleMapsUrl)) {
        await launchUrl(appleMapsUrl);
      } else {
        final Uri webUrl = Uri.parse("https://maps.google.com/?q=$lat,$lng");
        await launchUrl(webUrl, mode: LaunchMode.externalApplication);
      }
    }
  }

  void _showPointDetails(String id, Map<String, dynamic> data) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final isEn = appLocale.value.languageCode == 'en';
    final isEmergency = data['type'] == 'ACİL DURUM';
    final double lat = data['lat'] ?? 0.0;
    final double lng = data['lng'] ?? 0.0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection('users').doc(uid).collection('favorites').doc(id).snapshots(),
        builder: (context, favSnap) {
          bool isFav = favSnap.hasData && favSnap.data!.exists;
          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 20, right: 20, top: 20
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(data['customType'] ?? data['type'] ?? "Nokta", style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                if (data['note'] != null && data['note'] != "") Text(data['note']),
                const Divider(),
                ElevatedButton.icon(
                  icon: Icon(isEmergency ? Icons.volunteer_activism : Icons.check_circle_outline),
                  label: Text(isEmergency
                      ? (isEn ? "Intervened" : "Müdahale Ettim")
                      : (isEn ? "Filled" : "Doldurdum")),
                  onPressed: () => _handleFillingAndLogNotify(id, data),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: isEmergency ? Colors.red.shade700 : Colors.green,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 45)
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.directions, color: Colors.blue),
                  label: Text(isEn ? "Get Directions" : "Yol Tarifi Al"),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.blue, width: 1.5),
                    minimumSize: const Size(double.infinity, 45),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    _launchMapsDirections(lat, lng);
                  },
                ),
                const SizedBox(height: 5),
                ListTile(
                  leading: Icon(isFav ? Icons.star : Icons.star_border, color: Colors.amber),
                  title: Text(isEn ? "Favorited" : "Favori Konum Olarak İşaretle"),
                  trailing: isFav ? IconButton(
                    icon: const Icon(Icons.edit, color: Colors.blue),
                    onPressed: () => _showEditNameDialog(id, favSnap.data!['customName'] ?? ""),
                  ) : null,
                  onTap: () {
                    Navigator.pop(context);
                    _toggleFavorite(id, isFav, lat, lng);
                  },
                ),
                const SizedBox(height: 10),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<_MainNavigationPageState?> _showEditNameDialog(String docId, String currentName) async {
    final isEn = appLocale.value.languageCode == 'en';
    final editCtrl = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEn ? "Edit Name" : "İsmi Düzenle"),
        content: TextField(controller: editCtrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(isEn ? "Cancel" : "İptal")),
          ElevatedButton(
            onPressed: () async {
              await FirebaseFirestore.instance.collection('users').doc(FirebaseAuth.instance.currentUser?.uid).collection('favorites').doc(docId).update({'customName': editCtrl.text.trim()});
              if (mounted) Navigator.pop(context);
            },
            child: Text(isEn ? "Save" : "Kaydet"),
          ),
        ],
      ),
    );
  }

  Future<void> _sendSmartNotifications(double targetLat, double targetLng, String message) async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final usersSnap = await FirebaseFirestore.instance.collection('users').get();

    Position? currentUserPos;
    try {
      currentUserPos = await Geolocator.getLastKnownPosition();
    } catch (_) {}

    for (var userDoc in usersSnap.docs) {
      if (userDoc.id == currentUserId) continue;

      final userData = userDoc.data();
      double? userPrefRange = userData.containsKey('notifRange') ? (userData['notifRange'] as num).toDouble() : 1000.0;
      if (userPrefRange == 0.0) continue;

      bool shouldNotify = false;

      final favSnap = await FirebaseFirestore.instance.collection('users').doc(userDoc.id).collection('favorites').get();
      for (var f in favSnap.docs) {
        final fData = f.data();
        if(fData.containsKey('lat') && fData.containsKey('lng')) {
          double distToFav = Geolocator.distanceBetween(targetLat, targetLng, fData['lat'], fData['lng']);
          if(distToFav < 50) { shouldNotify = true; break; }
        }
      }

      if (!shouldNotify) {
        if (userPrefRange == -1) {
          shouldNotify = true;
        } else if (userPrefRange > 0 && currentUserPos != null) {
          double distToUser = Geolocator.distanceBetween(targetLat, targetLng, currentUserPos.latitude, currentUserPos.longitude);
          if (distToUser <= userPrefRange) shouldNotify = true;
        }
      }

      if (shouldNotify) {
        await FirebaseFirestore.instance.collection('users').doc(userDoc.id).collection('notifications').add({
          'message': message, 'timestamp': FieldValue.serverTimestamp(), 'lat': targetLat, 'lng': targetLng, 'isRead': false,
        });
      }
    }
  }

  Future<void> _handleFillingAndLogNotify(String pointId, Map<String, dynamic> pointData) async {
    final isEn = appLocale.value.languageCode == 'en';
    final picker = ImagePicker();
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final String type = pointData['customType'] ?? pointData['type'] ?? "Birim";

    final ImageSource? source = await showDialog<ImageSource>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEn ? "Select Photo Source" : "Fotoğraf Kaynağı Seçin"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, ImageSource.gallery),
            child: Text(isEn ? "Gallery" : "Galeri"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, ImageSource.camera),
            child: Text(isEn ? "Camera" : "Kamera"),
          ),
        ],
      ),
    );

    if (source == null) return;

    final XFile? photo = await picker.pickImage(source: source, imageQuality: 50);
    if (photo == null) return;

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    try {
      String fillerName = isEn ? "Someone" : "Bir kullanıcı";
      final fillerDoc = await FirebaseFirestore.instance.collection('users').doc(currentUserId).get();
      if (fillerDoc.exists) {
        fillerName = fillerDoc.data()?['username'] ?? fillerName;
      }

      String fileName = 'proofs/${pointId}_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final storageRef = FirebaseStorage.instanceFor(
        app: Firebase.app(),
        bucket: "feedmapflutter.firebasestorage.app",
      ).ref().child(fileName);

      final File file = File(photo.path);
      final Uint8List fileBytes = await file.readAsBytes();
      final SettableMetadata metadata = SettableMetadata(contentType: 'image/jpeg');

      final UploadTask uploadTask = storageRef.putData(fileBytes, metadata);
      final TaskSnapshot snapshot = await uploadTask;
      String downloadUrl = await snapshot.ref.getDownloadURL();

      String address = isEn ? "Unknown Location" : "Bilinmeyen Konum";
      try {
        List<Placemark> p = await placemarkFromCoordinates(pointData['lat'], pointData['lng']);
        if(p.isNotEmpty) address = "${p.first.subLocality}, ${p.first.thoroughfare}";
      } catch(_) {}

      await FirebaseFirestore.instance.collection('feeding_logs').add({
        'pointId': pointId, 'fedBy': currentUserId, 'fedByUsername': fillerName, 'fedAt': FieldValue.serverTimestamp(),
        'photoUrl': downloadUrl, 'type': type, 'lat': pointData['lat'], 'lng': pointData['lng'], 'address': address, 'thanksCount': 0,
        'thanksUsers': []
      });

      String msg = pointData['type'] == 'ACİL DURUM'
          ? (isEn ? "$fillerName intervened in an emergency!" : "$fillerName acil bir duruma müdahale etti!")
          : (isEn ? "$fillerName filled a spot: $type" : "$fillerName bir noktayı doldurdu: $type");

      await _sendSmartNotifications(pointData['lat'], pointData['lng'], msg);
      await FirebaseFirestore.instance.collection('feeding_points').doc(pointId).delete();

      if (mounted) {
        Navigator.pop(context);
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Hata: $e"), backgroundColor: Colors.red),
        );
      }
      debugPrint("Hata: $e");
    }
  }

  void _showReportDialog(LatLng pos) {
    final isEn = appLocale.value.languageCode == 'en';
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEn ? "New Report" : "Yeni Bildirim"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.restaurant, color: Colors.orange),
              title: Text(isEn ? "Feeding Point" : "Besleme Noktası"),
              onTap: () { Navigator.pop(context); _showFeedingDialog(pos); },
            ),
            ListTile(
              leading: const Icon(Icons.warning_amber_rounded, color: Colors.red),
              title: Text(isEn ? "Emergency / Injured" : "Acil Durum / Yaralı"),
              onTap: () { Navigator.pop(context); _showEmergencyDialog(pos); },
            ),
          ],
        ),
      ),
    );
  }

  void _showFeedingDialog(LatLng pos) {
    final isEn = appLocale.value.languageCode == 'en';
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEn ? "What did you add?" : "Ne eklediniz?"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(isEn ? "Only Food" : "Sadece Mama"), onTap: () => _savePoint(pos, 'Sadece Mama')),
            ListTile(title: Text(isEn ? "Only Water" : "Sadece Su"), onTap: () => _savePoint(pos, 'Sadece Su')),
            ListTile(title: Text(isEn ? "Food & Water" : "Mama & Su"), onTap: () => _savePoint(pos, 'Mama & Su')),
          ],
        ),
      ),
    );
  }

  void _showEmergencyDialog(LatLng pos) {
    final isEn = appLocale.value.languageCode == 'en';
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isEn ? "Emergency Report" : "Acil Durum Bildirimi"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _noteController, decoration: InputDecoration(hintText: isEn ? "Describe the situation..." : "Durumu açıklayın...")),
              const SizedBox(height: 15),
              ElevatedButton.icon(
                icon: const Icon(Icons.camera_alt),
                label: Text(isEn ? "Take Photo" : "Fotoğraf Çek"),
                onPressed: () async {
                  final picker = ImagePicker();
                  await picker.pickImage(source: ImageSource.camera);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(isEn ? "Cancel" : "İptal")),
            ElevatedButton(onPressed: () => _savePoint(pos, 'ACİL DURUM', note: _noteController.text), child: Text(isEn ? "Send" : "Gönder")),
          ],
        ),
      ),
    );
  }

  Future<void> _savePoint(LatLng pos, String type, {String? note}) async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final isEn = appLocale.value.languageCode == 'en';

    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }

    try {
      String creatorName = isEn ? "A user" : "Bir kullanıcı";
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(currentUserId).get();
      if (userDoc.exists) {
        creatorName = userDoc.data()?['username'] ?? creatorName;
      }

      String initialName = type;
      try {
        List<Placemark> placemarks = await placemarkFromCoordinates(pos.latitude, pos.longitude);
        if (placemarks.isNotEmpty) {
          Placemark place = placemarks.first;
          initialName = place.thoroughfare ?? place.street ?? place.subLocality ?? type;
          if (initialName.length < 3 && place.subLocality != null) {
            initialName = "${place.subLocality} $initialName";
          }
        }
      } catch (e) { debugPrint("İlk adres çözme hatası: $e"); }

      await FirebaseFirestore.instance.collection('feeding_points').add({
        'lat': pos.latitude, 'lng': pos.longitude, 'type': type, 'note': note,
        'customType': initialName,
        'timestamp': FieldValue.serverTimestamp(), 'userId': currentUserId,
      });

      String msg = type == 'ACİL DURUM'
          ? (isEn ? "CRITICAL: $creatorName reported an emergency!" : "KRİTİK: $creatorName acil durum bildirdi!")
          : (isEn ? "$creatorName added a new spot: $type needed." : "$creatorName yeni bir nokta ekledi: $type ihtiyacı var.");

      await _sendSmartNotifications(pos.latitude, pos.longitude, msg);
    } catch (e) {
      debugPrint("Hata oluştu: $e");
    }
  }

  Future<void> _toggleFavorite(String pointId, bool isFav, double lat, double lng) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final ref = FirebaseFirestore.instance.collection('users').doc(uid).collection('favorites').doc(pointId);
    if (isFav) {
      await ref.delete();
    } else {
      String address = "Favori Konum";
      try {
        List<Placemark> placemarks = await placemarkFromCoordinates(lat, lng);
        if (placemarks.isNotEmpty) {
          Placemark place = placemarks.first;
          address = place.thoroughfare ?? place.street ?? place.subLocality ?? "Favori Konum";

          if (address.length < 3 && place.subLocality != null) {
            address = "${place.subLocality} $address";
          }
        }
      } catch (e) { debugPrint("Adres hatası: $e"); }
      await ref.set({
        'at': FieldValue.serverTimestamp(),
        'lat': lat,
        'lng': lng,
        'customName': address,
      });
    }
  }

  void goToLocation(double lat, double lng) {
    setState(() => _selectedIndex = 0);
    Future.delayed(const Duration(milliseconds: 300), () {
      if (_mapController != null) {
        _mapController!.animateCamera( CameraUpdate.newCameraPosition(CameraPosition(target: LatLng(lat, lng), zoom: 18.0)));
      }
    });
  }

  Future<void> _determinePosition() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    try {
      Position position = await Geolocator.getCurrentPosition();
      if (mounted && _mapController != null) {
        _mapController!.animateCamera(CameraUpdate.newLatLngZoom(LatLng(position.latitude, position.longitude), 15));
      }
    } catch (e) { debugPrint("Konum hatası: $e"); }
  }

  @override
  Widget build(BuildContext context) {
    final isEn = appLocale.value.languageCode == 'en';
    final List<Widget> pages = [
      Stack(
        children: [
          GoogleMap(
            initialCameraPosition: const CameraPosition(target: LatLng(41.0082, 28.9784), zoom: 11),
            onMapCreated: (controller) => _mapController = controller,
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            markers: _markers,
            onLongPress: _showReportDialog,
          ),
          Positioned(
            top: 50, left: 15, right: 15,
            child: Material(
              elevation: 4, borderRadius: BorderRadius.circular(30),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(hintText: isEn ? "Search location..." : "Konum ara...", prefixIcon: const Icon(Icons.search), border: InputBorder.none),
                onSubmitted: (val) async {
                  try {
                    List<Location> locations = await locationFromAddress(val);
                    if (locations.isNotEmpty && mounted && _mapController != null) {
                      _mapController!.animateCamera(CameraUpdate.newLatLngZoom(LatLng(locations.first.latitude, locations.first.longitude), 15));
                    }
                  } catch (e) { if (!mounted) return; ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Adres bulunamadı."))); }
                },
              ),
            ),
          ),
          Positioned(
            bottom: 115,
            right: 12,
            child: SizedBox(
              width: 40,
              height: 40,
              child: FloatingActionButton(
                heroTag: "locBtn",
                mini: true,
                elevation: 4,
                backgroundColor: Colors.white,
                onPressed: _determinePosition,
                child: const Icon(Icons.my_location, color: Colors.green, size: 22),
              ),
            ),
          ),
        ],
      ),
      KonumlarimPage(userId: FirebaseAuth.instance.currentUser?.uid ?? "", onPointTap: goToLocation),
      const FeedPage(),
      ProfilePage(onLanguageChanged: () {
        setState(() {});
      }),
    ];
    return Scaffold(
      body: pages[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        onTap: (index) {
          setState(() => _selectedIndex = index);
          if (index == 0) {
            _determinePosition();
          }
        },
        items: [
          BottomNavigationBarItem(icon: const Icon(Icons.map), label: isEn ? 'Map' : 'Harita'),
          BottomNavigationBarItem(icon: const Icon(Icons.location_on), label: isEn ? 'Locations' : 'Konumlarım'),
          BottomNavigationBarItem(icon: const Icon(Icons.dynamic_feed), label: isEn ? 'Feed' : 'Akış'),
          BottomNavigationBarItem(icon: const Icon(Icons.person), label: isEn ? 'Profile' : 'Profil'),
        ],
      ),
    );
  }
}

// --- AKIŞ (FEED) SAYFASI ---
class FeedPage extends StatelessWidget {
  const FeedPage({super.key});

  Future<void> _deleteFeedLog(BuildContext context, String docId) async {
    final isEn = appLocale.value.languageCode == 'en';
    try {
      await FirebaseFirestore.instance.collection('feeding_logs').doc(docId).delete();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isEn ? "Post deleted from feed." : "Gönderi akıştan silindi.")),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Hata: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _handleThanksIncrement(DocumentSnapshot doc) async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    if (currentUserId == null) return;

    final data = doc.data() as Map<String, dynamic>?;
    final List<dynamic> thanksUsers = data != null && data.containsKey('thanksUsers')
        ? data['thanksUsers'] as List<dynamic>
        : [];

    if (thanksUsers.contains(currentUserId)) {
      await doc.reference.update({
        'thanksCount': FieldValue.increment(-1),
        'thanksUsers': FieldValue.arrayRemove([currentUserId])
      });
    } else {
      await doc.reference.update({
        'thanksCount': FieldValue.increment(1),
        'thanksUsers': FieldValue.arrayUnion([currentUserId])
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEn = appLocale.value.languageCode == 'en';
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(title: Text(isEn ? "Neighborhood Feed" : "Mahallemde Neler Oldu?")),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('feeding_logs').orderBy('fedAt', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          if (snapshot.data!.docs.isEmpty) return Center(child: Text(isEn ? "No activity yet." : "Henüz bir hareketlilik yok."));

          return ListView.builder(
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              final doc = snapshot.data!.docs[index];
              final data = doc.data() as Map<String, dynamic>;
              final isEmergency = data['type'] == 'ACİL DURUM';

              final List<dynamic> thanksUsers = data.containsKey('thanksUsers') ? data['thanksUsers'] as List<dynamic> : [];
              final bool hasThanked = thanksUsers.contains(currentUserId);

              return Card(
                margin: const EdgeInsets.all(12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      leading: const CircleAvatar(backgroundColor: Colors.green, child: Icon(Icons.person, color: Colors.white)),
                      title: Text("@${data['fedByUsername'] ?? 'user'}", style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(data['address'] ?? ""),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                        onPressed: () => _deleteFeedLog(context, doc.id),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Text(
                        isEmergency
                            ? (isEn ? "Intervened in an emergency!" : "Acil bir duruma müdahale etti!")
                            : (isEn ? "Filled a ${data['type']} spot." : "${data['type']} noktasını doldurdu."),
                        style: TextStyle(color: isEmergency ? Colors.red : Colors.black, fontWeight: FontWeight.w500),
                      ),
                    ),
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(0)),
                      child: Image.network(data['photoUrl'], fit: BoxFit.cover, width: double.infinity, height: 250),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: Row(
                        children: [
                          IconButton(
                            icon: Icon(hasThanked ? Icons.pets : Icons.pets_outlined, color: Colors.orange),
                            onPressed: () => _handleThanksIncrement(doc),
                          ),
                          Text("${data['thanksCount'] ?? 0} ${isEn ? 'Thanks' : 'Teşekkür'}"),
                        ],
                      ),
                    )
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// --- KONUMLARIM SAYFASI ---
class KonumlarimPage extends StatelessWidget {
  final String userId;
  final Function(double, double) onPointTap;
  const KonumlarimPage({super.key, required this.userId, required this.onPointTap});

  Future<void> _showEditDialogForRecentPoint(BuildContext context, String docId, String currentName) async {
    final isEn = appLocale.value.languageCode == 'en';
    final editCtrl = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEn ? "Edit Location Name" : "Konum İsmini Düzenle"),
        content: TextField(controller: editCtrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(isEn ? "Cancel" : "İptal")),
          ElevatedButton(
            onPressed: () async {
              await FirebaseFirestore.instance.collection('feeding_points').doc(docId).update({'customType': editCtrl.text.trim()});
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(isEn ? "Save" : "Kaydet"),
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEn = appLocale.value.languageCode == 'en';
    return Scaffold(
      appBar: AppBar(title: Text(isEn ? "My Locations" : "Konumlarım")),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(isEn ? "Favorite Locations" : "Favori Konumlarım", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.orange)),
            ),
          ),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('users').doc(userId).collection('favorites').snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SliverToBoxAdapter(child: Center(child: CircularProgressIndicator()));
              if (snapshot.data!.docs.isEmpty) return SliverToBoxAdapter(child: Center(child: Padding(padding: const EdgeInsets.all(8.0), child: Text(isEn ? "No favorites." : "Henüz favori yok."))));
              return SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  var doc = snapshot.data!.docs[index];
                  var favData = doc.data() as Map<String, dynamic>;
                  return _buildLocationItem(context, doc.id, true, customName: favData['customName'], lat: favData['lat'], lng: favData['lng']);
                }, childCount: snapshot.data!.docs.length),
              );
            },
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(isEn ? "Recent Locations" : "Son Gidilen Konumlar", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green)),
            ),
          ),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('feeding_points').where('userId', isEqualTo: userId).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) return const SliverToBoxAdapter(child: Center(child: Padding(padding: EdgeInsets.all(16), child: Text("Veri hatası."))));
              if (!snapshot.hasData) return const SliverToBoxAdapter(child: Center(child: CircularProgressIndicator()));
              if (snapshot.data!.docs.isEmpty) return SliverToBoxAdapter(child: Center(child: Padding(padding: const EdgeInsets.all(8.0), child: Text(isEn ? "No recent spots." : "Henüz gidilen yer yok."))));

              final docs = List<QueryDocumentSnapshot>.from(snapshot.data!.docs);
              docs.sort((a, b) {
                final aData = a.data() as Map<String, dynamic>?;
                final bData = b.data() as Map<String, dynamic>?;

                final aTime = aData != null && aData.containsKey('timestamp') ? aData['timestamp'] as Timestamp? : null;
                final bTime = bData != null && bData.containsKey('timestamp') ? bData['timestamp'] as Timestamp? : null;

                if (aTime == null && bTime == null) return 0;
                if (aTime == null) return 1;
                if (bTime == null) return -1;
                return bTime.compareTo(aTime);
              });

              return SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  var doc = docs[index];
                  var data = doc.data() as Map<String, dynamic>;
                  return _buildLocationItem(context, doc.id, false, lat: data['lat'], lng: data['lng'], type: data['type'], customType: data['customType']);
                }, childCount: docs.length),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLocationItem(BuildContext context, String pointId, bool isFromFavSection, {String? customName, double? lat, double? lng, String? type, String? customType}) {
    final isEn = appLocale.value.languageCode == 'en';
    final String displayName = isFromFavSection ? (customName ?? "Nokta") : (customType ?? type ?? "Nokta");

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(backgroundColor: Colors.green.shade100, child: const Icon(Icons.location_on, color: Colors.green)),
        title: Text(displayName),
        subtitle: Text(isEn ? "Tap to go" : "Gitmek için tıkla"),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit, size: 20, color: Colors.blue),
              onPressed: () {
                if (isFromFavSection) {
                  _showEditDialogInList(context, pointId, customName ?? "");
                } else {
                  _showEditDialogForRecentPoint(context, pointId, customType ?? type ?? "");
                }
              },
            ),
            StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance.collection('feeding_points').doc(pointId).snapshots(),
              builder: (context, pointSnap) {
                return StreamBuilder<DocumentSnapshot>(
                  stream: FirebaseFirestore.instance.collection('users').doc(userId).collection('favorites').doc(pointId).snapshots(),
                  builder: (context, favSnap) {
                    bool isFav = favSnap.hasData && favSnap.data!.exists;
                    return IconButton(
                      icon: Icon(isFav ? Icons.star : Icons.star_border, color: Colors.amber),
                      onPressed: () => _toggleFavoriteInList(pointId, isFav, lat ?? 0, lng ?? 0),
                    );
                  },
                );
              },
            ),
            IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _deletePoint(pointId, isFromFavSection)),
          ],
        ),
        onTap: () => onPointTap(lat ?? 0, lng ?? 0),
      ),
    );
  }

  Future<void> _showEditDialogInList(BuildContext context, String docId, String currentName) async {
    final isEn = appLocale.value.languageCode == 'en';
    final editCtrl = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEn ? "Edit Name" : "İsmi Düzenle"),
        content: TextField(controller: editCtrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(isEn ? "Cancel" : "İptal")),
          ElevatedButton(
            onPressed: () async {
              await FirebaseFirestore.instance.collection('users').doc(userId).collection('favorites').doc(docId).update({'customName': editCtrl.text.trim()});
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(isEn ? "Save" : "Kaydet"),
          )
        ],
      ),
    );
  }

  Future<void> _toggleFavoriteInList(String id, bool isFav, double lat, double lng) async {
    final ref = FirebaseFirestore.instance.collection('users').doc(userId).collection('favorites').doc(id);
    if (isFav) {
      ref.delete();
    } else {
      String address = "Favori Konum";
      try {
        List<Placemark> placemarks = await placemarkFromCoordinates(lat, lng);
        if (placemarks.isNotEmpty) {
          Placemark place = placemarks.first;
          address = place.thoroughfare ?? place.street ?? place.subLocality ?? "Favori Konum";

          if (address.length < 3 && place.subLocality != null) {
            address = "${place.subLocality} $address";
          }
        }
      } catch (e) { debugPrint("Adres hatası: $e"); }
      ref.set({'at': FieldValue.serverTimestamp(), 'lat': lat, 'lng': lng, 'customName': address});
    }
  }

  void _deletePoint(String id, bool onlyFromFav) {
    if (onlyFromFav) {
      FirebaseFirestore.instance.collection('users').doc(userId).collection('favorites').doc(id).delete();
    } else {
      FirebaseFirestore.instance.collection('feeding_points').doc(id).delete();
      FirebaseFirestore.instance.collection('users').doc(userId).collection('favorites').doc(id).delete();
    }
  }
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final isEn = appLocale.value.languageCode == 'en';
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return Scaffold(
      appBar: AppBar(title: Text(isEn ? "Notifications" : "Bildirimler")),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('users').doc(uid).collection('notifications').orderBy('timestamp', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return Center(child: Text(isEn ? "No notifications." : "Bildirim yok."));
          return ListView.builder(
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              final doc = snapshot.data!.docs[index];
              final data = doc.data() as Map<String, dynamic>;
              return Dismissible(
                key: Key(doc.id),
                background: Container(color: Colors.red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete, color: Colors.white)),
                onDismissed: (_) => doc.reference.delete(),
                child: Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: ListTile(
                    leading: const CircleAvatar(backgroundColor: Colors.orange, child: Icon(Icons.notifications, color: Colors.white)),
                    title: Text(isEn ? "Activity Update" : "Aktivite Güncellemesi"),
                    subtitle: Text(data['message'] ?? ""),
                    trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => doc.reference.delete()),
                    onTap: () { doc.reference.update({'isRead': true}); if (data['lat'] != null && data['lng'] != null) { Navigator.pop(context); mainNavKey.currentState?.goToLocation(data['lat'], data['lng']); } },
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// --- PROFİL SAYFASI ---
class ProfilePage extends StatefulWidget {
  final VoidCallback onLanguageChanged;
  const ProfilePage({super.key, required this.onLanguageChanged});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final isEn = appLocale.value.languageCode == 'en';
    return Scaffold(
      appBar: AppBar(title: Text(isEn ? "Profile" : "Profil")),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection('users').doc(user?.uid).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final userData = snapshot.data!.data() as Map<String, dynamic>?;
          return SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 30),
                const CircleAvatar(radius: 50, child: Icon(Icons.person, size: 50)),
                const SizedBox(height: 15),
                Text(userData?['fullName'] ?? '...', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                Text("@${userData?['username'] ?? '...'}", style: const TextStyle(fontSize: 16, color: Colors.grey)),
                const SizedBox(height: 30),
                const Divider(),
                ListTile(leading: const Icon(Icons.notifications, color: Colors.orange), title: Text(isEn ? "Notifications" : "Bildirimler"), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const NotificationsPage()))),
                ListTile(leading: const Icon(Icons.volunteer_activism, color: Colors.redAccent), title: Text(isEn ? "My Contributions" : "Katkılarım"), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => MyContributionsPage(userId: user?.uid ?? "")))),
                ListTile(leading: const Icon(Icons.settings, color: Colors.blue), title: Text(isEn ? "Settings" : "Ayarlar"), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsPage()))),
                ListTile(
                    leading: const Icon(Icons.language, color: Colors.orange),
                    title: Text(isEn ? "Language" : "Dil"),
                    trailing: Text(isEn ? "English" : "Türkçe", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                    onTap: () {
                      appLocale.value = Locale(isEn ? 'tr' : 'en');
                      widget.onLanguageChanged();
                    }
                ),
                ValueListenableBuilder<ThemeMode>(valueListenable: appTheme, builder: (context, mode, _) => SwitchListTile(secondary: const Icon(Icons.dark_mode, color: Colors.indigo), title: Text(isEn ? "Dark Mode" : "Karanlık Mod"), value: mode == ThemeMode.dark, onChanged: (v) => appTheme.value = v ? ThemeMode.dark : ThemeMode.light)),
                ListTile(leading: const Icon(Icons.logout, color: Colors.red), title: Text(isEn ? "Logout" : "Çıkış Yap"), onTap: () => FirebaseAuth.instance.signOut()),
              ],
            ),
          );
        },
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isEn = appLocale.value.languageCode == 'en';

    return Scaffold(
      appBar: AppBar(title: Text(isEn ? "Settings" : "Ayarlar")),
      body: ListView(
        children: [
          _buildSettingsTile(
            context,
            icon: Icons.notifications_none,
            title: isEn ? "Notification Settings" : "Bildirim Ayarları",
            subtitle: isEn ? "Manage range and alerts" : "Mesafe ve uyarıları yönet",
            destination: const NotificationSettingsPage(),
          ),
          _buildSettingsTile(
            context,
            icon: Icons.alternate_email,
            title: isEn ? "Change Username" : "Kullanıcı Adı Değiştir",
            subtitle: isEn ? "Update your profile handle" : "Profil adını güncelle",
            destination: const ChangeUsernamePage(),
          ),
          _buildSettingsTile(
            context,
            icon: Icons.lock_outline,
            title: isEn ? "Change Password" : "Şifre Değiştir",
            subtitle: isEn ? "Update security credentials" : "Güvenlik bilgilerini güncelle",
            destination: const ChangePasswordPage(),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsTile(BuildContext context, {required IconData icon, required String title, required String subtitle, required Widget destination}) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: Colors.green.shade50,
        child: Icon(icon, color: Colors.green),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => destination)),
    );
  }
}

class NotificationSettingsPage extends StatelessWidget {
  const NotificationSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isEn = appLocale.value.languageCode == 'en';
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(title: Text(isEn ? "Notification Settings" : "Bildirim Ayarları")),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final data = snapshot.data!.data() as Map<String, dynamic>?;
          double currentRange = (data != null && data.containsKey('notifRange')) ? (data['notifRange'] as num).toDouble() : 1000.0;

          return Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(isEn ? "Notification Range" : "Bildirim Mesafesi", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Text(isEn ? "Receive alerts for spots within this distance:" : "Bu mesafe içindeki noktalar için uyarı alırsınız:"),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(10)),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<double>(
                      value: currentRange,
                      isExpanded: true,
                      items: [
                        DropdownMenuItem(value: 0.0, child: Text(isEn ? "None" : "Bildirim Alma")),
                        const DropdownMenuItem(value: 100.0, child: Text("100 m")),
                        const DropdownMenuItem(value: 500.0, child: Text("500 m")),
                        const DropdownMenuItem(value: 1000.0, child: Text("1 km")),
                        const DropdownMenuItem(value: 5000.0, child: Text("5 km")),
                        DropdownMenuItem(value: -1.0, child: Text(isEn ? "All" : "Tümü")),
                      ],
                      onChanged: (val) {
                        if (val != null) FirebaseFirestore.instance.collection('users').doc(uid).update({'notifRange': val});
                      },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class ChangeUsernamePage extends StatefulWidget {
  const ChangeUsernamePage({super.key});
  @override
  State<ChangeUsernamePage> createState() => _ChangeUsernamePageState();
}

class _ChangeUsernamePageState extends State<ChangeUsernamePage> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEn = appLocale.value.languageCode == 'en';
    return Scaffold(
      appBar: AppBar(title: Text(isEn ? "Username" : "Kullanıcı Adı")),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            TextField(
              controller: _controller,
              decoration: InputDecoration(
                labelText: isEn ? "New Username" : "Yeni Kullanıcı Adı",
                border: const OutlineInputBorder(),
                prefixText: "@ ",
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50), backgroundColor: Colors.green, foregroundColor: Colors.white),
              onPressed: () async {
                if (_controller.text.trim().isNotEmpty) {
                  await FirebaseFirestore.instance.collection('users').doc(FirebaseAuth.instance.currentUser?.uid).update({
                    'username': _controller.text.trim().toLowerCase()
                  });
                  if (mounted) Navigator.pop(context);
                }
              },
              child: Text(isEn ? "Update" : "Güncelle"),
            ),
          ],
        ),
      ),
    );
  }
}

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});
  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _passController = TextEditingController();

  @override
  void dispose() {
    _passController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEn = appLocale.value.languageCode == 'en';
    return Scaffold(
      appBar: AppBar(title: Text(isEn ? "Password" : "Şifre")),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            TextField(
              controller: _passController,
              obscureText: true,
              decoration: InputDecoration(
                labelText: isEn ? "New Password" : "Yeni Şifre",
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(double.infinity, 50), backgroundColor: Colors.green, foregroundColor: Colors.white),
              onPressed: () async {
                try {
                  if (_passController.text.length >= 6) {
                    await FirebaseAuth.instance.currentUser?.updatePassword(_passController.text.trim());
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isEn ? "Password Updated" : "Şifre Güncellendi")));
                      Navigator.pop(context);
                    }
                  }
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                }
              },
              child: Text(isEn ? "Change Password" : "Şifreyi Değiştir"),
            ),
          ],
        ),
      ),
    );
  }
}

// --- AKILLI VE GÜVENLİ KATKILARIM (MY CONTRIBUTIONS) SAYFASI ---
class MyContributionsPage extends StatelessWidget {
  final String userId;
  const MyContributionsPage({super.key, required this.userId});

  Future<void> _deleteContribution(BuildContext context, String docId) async {
    final isEn = appLocale.value.languageCode == 'en';
    try {
      await FirebaseFirestore.instance.collection('feeding_logs').doc(docId).delete();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isEn ? "Contribution deleted." : "Katkı başarıyla silindi.")),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Hata: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deleteAllContributions(BuildContext context, List<QueryDocumentSnapshot> snapshots) async {
    final isEn = appLocale.value.languageCode == 'en';

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEn ? "Delete All?" : "Tümünü Sil?"),
        content: Text(isEn
            ? "Are you sure you want to delete all your contributions?"
            : "Tüm katkı geçmişinizi silmek istediğinize emin misiniz?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(isEn ? "Cancel" : "İptal"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(context, true),
            child: Text(isEn ? "Delete All" : "Tümünü Sil"),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      WriteBatch batch = FirebaseFirestore.instance.batch();
      for (var doc in snapshots) {
        batch.delete(doc.reference);
      }
      await batch.commit();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isEn ? "All contributions cleared." : "Tüm katkı geçmişiniz temizlendi.")),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Hata: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEn = appLocale.value.languageCode == 'en';
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('feeding_logs')
          .where('fedBy', isEqualTo: userId)
          .snapshots(),
      builder: (context, snapshot) {
        final List<QueryDocumentSnapshot> docs = snapshot.hasData ? snapshot.data!.docs : [];

        return Scaffold(
          appBar: AppBar(
            title: Text(isEn ? "My Contributions" : "Katkılarım"),
            actions: [
              if (docs.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.delete_sweep, color: Colors.red, size: 28),
                  tooltip: isEn ? "Delete All" : "Tümünü Sil",
                  onPressed: () => _deleteAllContributions(context, docs),
                ),
            ],
          ),
          body: Builder(
            builder: (context) {
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      "Hata oluştu: ${snapshot.error}",
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                );
              }

              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              if (docs.isEmpty) return Center(child: Text(isEn ? "No contributions yet." : "Henüz bir katkınız yok."));

              final sortedDocs = List<QueryDocumentSnapshot>.from(docs);

              sortedDocs.sort((a, b) {
                final aData = a.data() as Map<String, dynamic>?;
                final bData = b.data() as Map<String, dynamic>?;

                final aTime = aData != null && aData.containsKey('fedAt') ? aData['fedAt'] as Timestamp? : null;
                final bTime = bData != null && bData.containsKey('fedAt') ? bData['fedAt'] as Timestamp? : null;

                if (aTime == null && bTime == null) return 0;
                if (aTime == null) return 1;
                if (bTime == null) return -1;
                return bTime.compareTo(aTime);
              });

              return ListView.builder(
                itemCount: sortedDocs.length,
                itemBuilder: (context, index) {
                  final doc = sortedDocs[index];
                  final data = doc.data() as Map<String, dynamic>;
                  final String photoUrl = data['photoUrl'] ?? "https://images.unsplash.com/photo-1543466835-00a7907e9de1?q=80&w=500";

                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: ListTile(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          photoUrl,
                          width: 50,
                          height: 50,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => const Icon(Icons.pets, color: Colors.green),
                        ),
                      ),
                      title: Text(data['type'] ?? "Besleme"),
                      subtitle: Text(data['address'] ?? ""),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.delete, color: Colors.redAccent, size: 22),
                            onPressed: () => _deleteContribution(context, doc.id),
                          ),
                          const Icon(Icons.chevron_right, color: Colors.grey),
                        ],
                      ),
                      onTap: () => _showContributionDetails(context, data),
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  void _showContributionDetails(BuildContext context, Map<String, dynamic> data) {
    final isEn = appLocale.value.languageCode == 'en';
    final String photoUrl = data['photoUrl'] ?? "https://images.unsplash.com/photo-1543466835-00a7907e9de1?q=80&w=500";

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        contentPadding: EdgeInsets.zero,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.network(
              photoUrl,
              errorBuilder: (context, error, stackTrace) => const SizedBox(height: 150, child: Icon(Icons.pets, size: 50, color: Colors.green)),
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("${isEn ? 'Type' : 'Tür'}: ${data['type']}", style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text("${isEn ? 'Address' : 'Adres'}: ${data['address'] ?? '-'}"),
                  const SizedBox(height: 8),
                  Text("${isEn ? 'Date' : 'Tarih'}: ${data['fedAt'] != null ? (data['fedAt'] as Timestamp).toDate().toString().substring(0, 16) : '-'}"),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(isEn ? "Close" : "Kapat"))
        ],
      ),
    );
  }
}

class ValueListenableBuilder2<A, B> extends StatelessWidget {
  final ValueListenable<A> first;
  final ValueListenable<B> second;
  final Widget Function(BuildContext, A, B, Widget?) builder;
  const ValueListenableBuilder2({super.key, required this.first, required this.second, required this.builder});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<A>(valueListenable: first, builder: (context, a, child) => ValueListenableBuilder<B>(valueListenable: second, builder: (context, b, child) => builder(context, a, b, child)));
}