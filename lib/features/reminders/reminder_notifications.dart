import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const reminderChannel = MethodChannel('billang/reminders');
bool get supportsPhoneReminders =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

final reminderDataChanged = ValueNotifier<int>(0);

void refreshBillieReminders() => reminderDataChanged.value++;
