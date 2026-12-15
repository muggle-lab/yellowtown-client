// Public client configuration for both Supabase environments.
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';

FirebaseOptions get pushFirebaseOptions => FirebaseOptions(
  projectId: 'yellowtown-e4967',
  messagingSenderId: '320249370997',
  apiKey: Platform.isIOS
      ? 'AIzaSyCIbNfXIDd9zw1OcJto2aHVd7zlwY_YAFk'
      : 'AIzaSyBspATmmWmjLknVCBqBh3XfdXqjKQWdVRk',
  appId: Platform.isIOS
      ? '1:320249370997:ios:fa6dcf5f408d34673ddb3c'
      : '1:320249370997:android:49c328e3bc71b3213ddb3c',
  iosBundleId: 'com.mugglelab.yellowtown',
);
