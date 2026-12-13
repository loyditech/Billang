import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';
import '../../core/widgets/billang_widgets.dart';
import '../reminders/reminder_notifications.dart';

class PayLandlordScreen extends StatefulWidget {
  const PayLandlordScreen({
    required this.client,
    required this.bill,
    required this.room,
    required this.confirmedTotal,
    required this.confirmedMemberCount,
    required this.totalMemberCount,
    this.subtitle,
    super.key,
  });

  final SupabaseClient client;
  final Map<String, dynamic> bill;
  final Map<String, dynamic> room;
  final num confirmedTotal;
  final int confirmedMemberCount;
  final int totalMemberCount;
  final String? subtitle;

  @override
  State<PayLandlordScreen> createState() => _PayLandlordScreenState();
}

class _PayLandlordScreenState extends State<PayLandlordScreen> {
  final _picker = ImagePicker();
  late final TextEditingController _amountController;
  final _referenceController = TextEditingController();

  DateTime _paidDate = DateTime.now();
  String _method = 'gcash';
  String? _uploadedReceipt;
  XFile? _receiptFile;
  Uint8List? _receiptBytes;
  bool _submitting = false;

  String get _billId => widget.bill['id'].toString();

  String get _roomId {
    final fromBill = widget.bill['room_id']?.toString().trim();
    if (fromBill != null && fromBill.isNotEmpty) return fromBill;
    final nested = widget.room['rooms'];
    final direct =
        widget.room['id'] ??
        widget.room['room_id'] ??
        (nested is Map ? nested['id'] : null);
    return (direct ?? '').toString().trim();
  }

  String get _roomName {
    final nested = widget.room['rooms'];
    final name = widget.room['name'] ?? (nested is Map ? nested['name'] : null);
    final trimmed = (name ?? '').toString().trim();
    return trimmed.isEmpty ? 'your room' : trimmed;
  }

  num get _billTotal => (widget.bill['total_amount'] as num?) ?? 0;

  @override
  void initState() {
    super.initState();
    final initialAmount = _billTotal > 0 ? _billTotal : widget.confirmedTotal;
    _amountController = TextEditingController(
      text: _formatInputAmount(initialAmount),
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  String _formatInputAmount(num value) {
    final parts = value.toStringAsFixed(2).split('.');
    final whole = parts.first.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '$whole.${parts.last}';
  }

  num? _parseAmount(String raw) {
    final cleaned = raw.replaceAll(',', '').replaceAll('₱', '').trim();
    return num.tryParse(cleaned);
  }

  String _formatDateLabel(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  String _formatHeaderSubtitle() {
    if (widget.subtitle != null && widget.subtitle!.trim().isNotEmpty) {
      return widget.subtitle!;
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final created = DateTime.tryParse(
      widget.bill['created_at'] as String? ?? '',
    )?.toLocal();
    final due = DateTime.tryParse(widget.bill['due_date'] as String? ?? '')
        ?.toLocal();
    if (created != null && due != null) {
      return '${months[created.month - 1]} ${created.day} – '
          '${months[due.month - 1]} ${due.day}';
    }
    if (due != null) {
      return 'Due ${months[due.month - 1]} ${due.day}';
    }
    return 'Actual bill';
  }

  String _formatFileSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    final kb = (bytes / 1024).ceil().clamp(1, 9999);
    return '$kb KB';
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _paidDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: BillangColors.teal,
            onPrimary: Colors.white,
            surface: BillangColors.paper,
            onSurface: BillangColors.ink,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _paidDate = picked);
    }
  }

  Future<void> _chooseReceiptSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: BillangColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Attach landlord receipt',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: BillangColors.ink,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: BillangColors.mint,
                  child: Icon(
                    Icons.photo_library_rounded,
                    color: BillangColors.teal,
                  ),
                ),
                title: const Text(
                  'Choose from gallery',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text('Screenshot of GCash, Maya, or bank slip'),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: BillangColors.goldSoft,
                  child: Icon(
                    Icons.camera_alt_rounded,
                    color: BillangColors.ink,
                  ),
                ),
                title: const Text(
                  'Take a photo',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: const Text(
                  'Snap a printed receipt or acknowledgment',
                ),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null) return;

    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1800,
        maxHeight: 1800,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _uploadedReceipt = null;
        _receiptFile = picked;
        _receiptBytes = bytes;
      });
    } catch (_) {
      if (mounted) {
        showBillangNotice(context, 'Could not load image. Please try again.');
      }
    }
  }

  String _mimeForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'heic':
        return 'image/heic';
      case 'heif':
        return 'image/heif';
      default:
        return 'image/jpeg';
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;

    final amount = _parseAmount(_amountController.text);
    if (amount == null || amount <= 0 || amount != _billTotal) {
      showBillangNotice(
        context,
        'Enter the full bill amount to mark it as paid.',
      );
      return;
    }
    if (_receiptFile == null || _receiptBytes == null) {
      showBillangNotice(
        context,
        'Please attach a receipt photo before marking as paid.',
      );
      return;
    }
    if (_roomId.isEmpty) {
      showBillangNotice(context, 'Missing room information.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final rawName = _receiptFile!.name;
      final dotIndex = rawName.lastIndexOf('.');
      final ext = dotIndex != -1 && dotIndex < rawName.length - 1
          ? rawName.substring(dotIndex + 1).toLowerCase()
          : 'jpg';
      final safeExt =
          const ['jpg', 'jpeg', 'png', 'webp', 'heic', 'heif'].contains(ext)
          ? ext
          : 'jpg';

      final storagePath =
          _uploadedReceipt ??
          '$_roomId/$_billId/receipt_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

      if (_uploadedReceipt == null) {
        await widget.client.storage
            .from('bill-receipts')
            .uploadBinary(
              storagePath,
              _receiptBytes!,
              fileOptions: FileOptions(
                contentType: _mimeForExtension(safeExt),
                upsert: false,
              ),
            );

        _uploadedReceipt = storagePath;
      }
      final now = DateTime.now();
      final paidTimestamp = DateTime(
        _paidDate.year,
        _paidDate.month,
        _paidDate.day,
        now.hour,
        now.minute,
        now.second,
      ).toUtc().toIso8601String();

      await widget.client.rpc<void>(
        'mark_bill_paid_to_landlord',
        params: {
          'target_bill': _billId,
          'paid_amount': amount,
          'paid_at': paidTimestamp,
          'reference_number': _referenceController.text.trim(),
          'payment_method': _method,
          'receipt_path': storagePath,
        },
      );
      refreshBillieReminders();

      if (!mounted) return;
      showBillangNotice(context, 'Marked as paid to landlord!');
      Navigator.of(context).pop(true);
    } on StorageException catch (e) {
      if (mounted) showBillangNotice(context, e.message);
    } on PostgrestException catch (e) {
      final path = _uploadedReceipt;
      if (path != null) {
        try {
          final saved = await widget.client
              .from('bills')
              .select('receipt_storage_path')
              .eq('id', _billId)
              .single();
          if (saved['receipt_storage_path'] == path) {
            refreshBillieReminders();
            if (mounted) Navigator.of(context).pop(true);
            return;
          }
          await widget.client.storage.from('bill-receipts').remove([path]);
          _uploadedReceipt = null;
        } catch (_) {
          // Keep the upload available for a retry when connectivity returns.
        }
      }
      if (mounted) showBillangNotice(context, e.message);
    } catch (_) {
      if (mounted) {
        showBillangNotice(context, 'Could not record payment. Try again.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = (widget.bill['title'] as String?) ?? 'Bill';
    final isCollectionComplete =
        _billTotal > 0 && widget.confirmedTotal >= _billTotal;

    return Scaffold(
      backgroundColor: BillangColors.cream,
      appBar: AppBar(
        backgroundColor: BillangColors.cream,
        foregroundColor: BillangColors.ink,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 74,
        leadingWidth: 56,
        leading: Padding(
          padding: const EdgeInsets.only(left: 8, top: 8),
          child: IconButton(
            onPressed: _submitting ? null : () => Navigator.pop(context, false),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
        ),
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Pay landlord',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: BillangColors.ink,
                  fontFamily: 'Baloo 2',
                  height: 1.1,
                ),
              ),
              Text(
                '$title · ${_formatHeaderSubtitle()}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: BillangColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  // 1. Dual-Tone Status Card
                  Container(
                    decoration: BoxDecoration(
                      color: BillangColors.paper,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: BillangColors.borderSoft,
                        width: 1.5,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: isCollectionComplete
                                      ? BillangColors.teal
                                      : BillangColors.mint,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  isCollectionComplete
                                      ? Icons.check_rounded
                                      : Icons.group_rounded,
                                  size: 19,
                                  color: isCollectionComplete
                                      ? Colors.white
                                      : BillangColors.teal,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isCollectionComplete
                                          ? 'Collection complete'
                                          : 'Collecting shares',
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: BillangColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      '${formatPeso(widget.confirmedTotal)} confirmed from '
                                      '${widget.confirmedMemberCount} '
                                      'roommate${widget.confirmedMemberCount == 1 ? '' : 's'}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: BillangColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: const BoxDecoration(
                            color: BillangColors.goldSoft,
                            border: Border(
                              top: BorderSide(
                                color: BillangColors.borderSoft,
                                width: 1.2,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              CustomPaint(
                                size: const Size(34, 34),
                                painter: _DashedCircleClockPainter(),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Landlord payment',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: BillangColors.ink,
                                      ),
                                    ),
                                    SizedBox(height: 1),
                                    Text(
                                      'Not recorded yet',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF7A5600),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // 2. Amount Input
                  // 2. Amount Input
                  const Text(
                    'Amount you paid the landlord',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: BillangColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _amountController,
                    enabled: !_submitting,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: BillangColors.ink,
                      letterSpacing: -0.4,
                    ),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: BillangColors.paper,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      prefixIcon: const Padding(
                        padding: EdgeInsets.only(left: 16, right: 8),
                        child: Text(
                          '₱',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: BillangColors.muted,
                          ),
                        ),
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 0,
                        minHeight: 0,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: const BorderSide(
                          color: BillangColors.teal,
                          width: 2.2,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: const BorderSide(
                          color: BillangColors.teal,
                          width: 2.2,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: const BorderSide(
                          color: BillangColors.teal,
                          width: 2.2,
                        ),
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: const BorderSide(
                          color: BillangColors.borderSoft,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  // 3. Date Paid & Reference No.
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Date paid',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: BillangColors.ink,
                              ),
                            ),
                            const SizedBox(height: 8),
                            InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: _submitting ? null : _pickDate,
                              child: Container(
                                height: 54,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                alignment: Alignment.centerLeft,
                                decoration: BoxDecoration(
                                  color: BillangColors.paper,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: BillangColors.borderSoft,
                                    width: 1.5,
                                  ),
                                ),
                                child: Text(
                                  _formatDateLabel(_paidDate),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: BillangColors.ink,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Reference no.',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: BillangColors.ink,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 54,
                              child: TextField(
                                controller: _referenceController,
                                enabled: !_submitting,
                                textInputAction: TextInputAction.done,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: BillangColors.ink,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'e.g. 5521 3398',
                                  hintStyle: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: BillangColors.muted,
                                  ),
                                  filled: true,
                                  fillColor: BillangColors.paper,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 15,
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    borderSide: const BorderSide(
                                      color: BillangColors.borderSoft,
                                      width: 1.5,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    borderSide: const BorderSide(
                                      color: BillangColors.teal,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  DropdownButtonFormField<String>(
                    initialValue: _method,
                    decoration: const InputDecoration(
                      labelText: 'Payment method',
                    ),
                    items: const [
                      DropdownMenuItem(value: 'gcash', child: Text('GCash')),
                      DropdownMenuItem(value: 'maya', child: Text('Maya')),
                      DropdownMenuItem(value: 'bank', child: Text('Bank')),
                      DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    ],
                    onChanged: _submitting
                        ? null
                        : (value) => setState(() => _method = value!),
                  ),
                  const SizedBox(height: 16),
                  // 4. Receipt Upload Container
                  const Text(
                    'Receipt',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: BillangColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _DashedReceiptBox(
                    child: _receiptFile == null
                        ? InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: _submitting ? null : _chooseReceiptSource,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 22,
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: BillangColors.paper,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: BillangColors.teal,
                                        width: 1.8,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.upload_file_rounded,
                                      color: BillangColors.teal,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Upload or snap receipt',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: BillangColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'JPG, PNG, or HEIC up to 10 MB',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: BillangColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                _ReceiptDocumentThumbnail(bytes: _receiptBytes),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _receiptFile!.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w900,
                                          color: BillangColors.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${_formatFileSize(_receiptBytes?.length ?? 0)} · added just now',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: BillangColors.muted,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          OutlinedButton.icon(
                                            onPressed: _submitting
                                                ? null
                                                : _chooseReceiptSource,
                                            icon: const Icon(
                                              Icons.camera_alt_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('Replace'),
                                            style: OutlinedButton.styleFrom(
                                              backgroundColor:
                                                  BillangColors.paper,
                                              foregroundColor:
                                                  BillangColors.ink,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 8,
                                                  ),
                                              minimumSize: const Size(0, 36),
                                              side: const BorderSide(
                                                color: BillangColors.borderSoft,
                                                width: 1.5,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              textStyle: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          TextButton(
                                            onPressed: _submitting
                                                ? null
                                                : () => setState(() {
                                                    _receiptFile = null;
                                                    _receiptBytes = null;
                                                  }),
                                            style: TextButton.styleFrom(
                                              foregroundColor: const Color(
                                                0xFFC63D2F,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 8,
                                                  ),
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                              textStyle: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            child: const Text('Remove'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),

                  const SizedBox(height: 14),

                  // 5. Room Visibility Note
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.lock_outline_rounded,
                          size: 17,
                          color: BillangColors.muted,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.38,
                              fontWeight: FontWeight.w500,
                              color: BillangColors.muted,
                            ),
                            children: [
                              TextSpan(
                                text: 'Everyone in $_roomName will see ',
                              ),
                              const TextSpan(
                                text: 'Paid to landlord',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: BillangColors.ink,
                                ),
                              ),
                              const TextSpan(
                                text: ' and can open this receipt. Only room members can.',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 6. Sticky Bottom CTA
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: BillangButton(
                label: _submitting
                    ? 'Saving receipt…'
                    : 'Mark as paid to landlord',
                onPressed: _submitting ? null : _submit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptDocumentThumbnail extends StatelessWidget {
  const _ReceiptDocumentThumbnail({required this.bytes});

  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 66,
      height: 82,
      decoration: BoxDecoration(
        color: BillangColors.paper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BillangColors.ink, width: 1.8),
        boxShadow: const [
          BoxShadow(color: BillangColors.ink, offset: Offset(2, 2)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: bytes != null
          ? Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(bytes!, fit: BoxFit.cover),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: BillangColors.teal,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            )
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: const BoxDecoration(
                      color: BillangColors.teal,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                  ),
                  _line(double.infinity),
                  _line(double.infinity),
                  _line(28),
                ],
              ),
            ),
    );
  }

  Widget _line(double width) => Container(
    width: width,
    height: 3.5,
    decoration: BoxDecoration(
      color: const Color(0xFFD6C7B2),
      borderRadius: BorderRadius.circular(99),
    ),
  );
}

class _DashedReceiptBox extends StatelessWidget {
  const _DashedReceiptBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(
        color: BillangColors.teal,
        radius: 18,
        strokeWidth: 1.8,
      ),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFFDDEFEA),
          borderRadius: BorderRadius.circular(18),
        ),
        child: child,
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
  });

  final Color color;
  final double radius;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);

    const dashLength = 7.0;
    const dashGap = 5.0;

    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + dashGap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.strokeWidth != strokeWidth;
}

class _DashedCircleClockPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 1.5;

    final dashPaint = Paint()
      ..color = const Color(0xFF8A6200)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final circlePath = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    const dashLen = 4.0;
    const gapLen = 3.5;
    for (final metric in circlePath.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        final next = (d + dashLen).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(d, next), dashPaint);
        d += dashLen + gapLen;
      }
    }

    final handsPath = Path()
      ..moveTo(center.dx, center.dy - 6)
      ..lineTo(center.dx, center.dy)
      ..lineTo(center.dx + 4.5, center.dy + 2.5);
    canvas.drawPath(handsPath, dashPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
