// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'models.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$SourceInfo {

 String get label; String get priority;
/// Create a copy of SourceInfo
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SourceInfoCopyWith<SourceInfo> get copyWith => _$SourceInfoCopyWithImpl<SourceInfo>(this as SourceInfo, _$identity);

  /// Serializes this SourceInfo to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as SourceInfo;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SourceInfo&&(identical(other.label, _this.label) || other.label == _this.label)&&(identical(other.priority, _this.priority) || other.priority == _this.priority));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SourceInfo;
  return Object.hash(runtimeType,_this.label,_this.priority);
}

@override
String toString() {
  final _this = this as SourceInfo;
  return 'SourceInfo(label: ${_this.label}, priority: ${_this.priority})';
}


}

/// @nodoc
abstract mixin class $SourceInfoCopyWith<$Res>  {
  factory $SourceInfoCopyWith(SourceInfo value, $Res Function(SourceInfo) _then) = _$SourceInfoCopyWithImpl;
@useResult
$Res call({
 String label, String priority
});




}
/// @nodoc
class _$SourceInfoCopyWithImpl<$Res>
    implements $SourceInfoCopyWith<$Res> {
  _$SourceInfoCopyWithImpl(this._self, this._then);

  final SourceInfo _self;
  final $Res Function(SourceInfo) _then;

/// Create a copy of SourceInfo
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? label = null,Object? priority = null,}) {
  return _then(SourceInfo(
label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,priority: null == priority ? _self.priority : priority // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [SourceInfo].
extension SourceInfoPatterns on SourceInfo {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SourceInfo value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SourceInfo() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SourceInfo value)  $default,){
final _that = this;
switch (_that) {
case _SourceInfo():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SourceInfo value)?  $default,){
final _that = this;
switch (_that) {
case _SourceInfo() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String label,  String priority)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SourceInfo() when $default != null:
return $default(_that.label,_that.priority);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String label,  String priority)  $default,) {final _that = this;
switch (_that) {
case _SourceInfo():
return $default(_that.label,_that.priority);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String label,  String priority)?  $default,) {final _that = this;
switch (_that) {
case _SourceInfo() when $default != null:
return $default(_that.label,_that.priority);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SourceInfo implements SourceInfo {
  const _SourceInfo({required this.label, required this.priority});
  factory _SourceInfo.fromJson(Map<String, dynamic> json) => _$SourceInfoFromJson(json);

@override final  String label;
@override final  String priority;

/// Create a copy of SourceInfo
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SourceInfoCopyWith<_SourceInfo> get copyWith => __$SourceInfoCopyWithImpl<_SourceInfo>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SourceInfoToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SourceInfo&&(identical(other.label, label) || other.label == label)&&(identical(other.priority, priority) || other.priority == priority));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,label,priority);
}

@override
String toString() {
    return 'SourceInfo(label: $label, priority: $priority)';
}


}

/// @nodoc
abstract mixin class _$SourceInfoCopyWith<$Res> implements $SourceInfoCopyWith<$Res> {
  factory _$SourceInfoCopyWith(_SourceInfo value, $Res Function(_SourceInfo) _then) = __$SourceInfoCopyWithImpl;
@override @useResult
$Res call({
 String label, String priority
});




}
/// @nodoc
class __$SourceInfoCopyWithImpl<$Res>
    implements _$SourceInfoCopyWith<$Res> {
  __$SourceInfoCopyWithImpl(this._self, this._then);

  final _SourceInfo _self;
  final $Res Function(_SourceInfo) _then;

/// Create a copy of SourceInfo
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? label = null,Object? priority = null,}) {
  return _then(_SourceInfo(
label: null == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String,priority: null == priority ? _self.priority : priority // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}


/// @nodoc
mixin _$ParsedFields {

 String get kind; num get confidence; String? get type; int? get amount; String? get last4; String? get merchant; String? get ref; String? get date;
/// Create a copy of ParsedFields
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ParsedFieldsCopyWith<ParsedFields> get copyWith => _$ParsedFieldsCopyWithImpl<ParsedFields>(this as ParsedFields, _$identity);

  /// Serializes this ParsedFields to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ParsedFields;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ParsedFields&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.confidence, _this.confidence) || other.confidence == _this.confidence)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.amount, _this.amount) || other.amount == _this.amount)&&(identical(other.last4, _this.last4) || other.last4 == _this.last4)&&(identical(other.merchant, _this.merchant) || other.merchant == _this.merchant)&&(identical(other.ref, _this.ref) || other.ref == _this.ref)&&(identical(other.date, _this.date) || other.date == _this.date));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ParsedFields;
  return Object.hash(runtimeType,_this.kind,_this.confidence,_this.type,_this.amount,_this.last4,_this.merchant,_this.ref,_this.date);
}

@override
String toString() {
  final _this = this as ParsedFields;
  return 'ParsedFields(kind: ${_this.kind}, confidence: ${_this.confidence}, type: ${_this.type}, amount: ${_this.amount}, last4: ${_this.last4}, merchant: ${_this.merchant}, ref: ${_this.ref}, date: ${_this.date})';
}


}

/// @nodoc
abstract mixin class $ParsedFieldsCopyWith<$Res>  {
  factory $ParsedFieldsCopyWith(ParsedFields value, $Res Function(ParsedFields) _then) = _$ParsedFieldsCopyWithImpl;
@useResult
$Res call({
 String kind, num confidence, String? type, int? amount, String? last4, String? merchant, String? ref, String? date
});




}
/// @nodoc
class _$ParsedFieldsCopyWithImpl<$Res>
    implements $ParsedFieldsCopyWith<$Res> {
  _$ParsedFieldsCopyWithImpl(this._self, this._then);

  final ParsedFields _self;
  final $Res Function(ParsedFields) _then;

/// Create a copy of ParsedFields
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? kind = null,Object? confidence = null,Object? type = freezed,Object? amount = freezed,Object? last4 = freezed,Object? merchant = freezed,Object? ref = freezed,Object? date = freezed,}) {
  return _then(ParsedFields(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,confidence: null == confidence ? _self.confidence : confidence // ignore: cast_nullable_to_non_nullable
as num,type: freezed == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String?,amount: freezed == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int?,last4: freezed == last4 ? _self.last4 : last4 // ignore: cast_nullable_to_non_nullable
as String?,merchant: freezed == merchant ? _self.merchant : merchant // ignore: cast_nullable_to_non_nullable
as String?,ref: freezed == ref ? _self.ref : ref // ignore: cast_nullable_to_non_nullable
as String?,date: freezed == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ParsedFields].
extension ParsedFieldsPatterns on ParsedFields {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ParsedFields value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ParsedFields() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ParsedFields value)  $default,){
final _that = this;
switch (_that) {
case _ParsedFields():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ParsedFields value)?  $default,){
final _that = this;
switch (_that) {
case _ParsedFields() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String kind,  num confidence,  String? type,  int? amount,  String? last4,  String? merchant,  String? ref,  String? date)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ParsedFields() when $default != null:
return $default(_that.kind,_that.confidence,_that.type,_that.amount,_that.last4,_that.merchant,_that.ref,_that.date);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String kind,  num confidence,  String? type,  int? amount,  String? last4,  String? merchant,  String? ref,  String? date)  $default,) {final _that = this;
switch (_that) {
case _ParsedFields():
return $default(_that.kind,_that.confidence,_that.type,_that.amount,_that.last4,_that.merchant,_that.ref,_that.date);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String kind,  num confidence,  String? type,  int? amount,  String? last4,  String? merchant,  String? ref,  String? date)?  $default,) {final _that = this;
switch (_that) {
case _ParsedFields() when $default != null:
return $default(_that.kind,_that.confidence,_that.type,_that.amount,_that.last4,_that.merchant,_that.ref,_that.date);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ParsedFields implements ParsedFields {
  const _ParsedFields({this.kind = 'unknown', this.confidence = 0, this.type, this.amount, this.last4, this.merchant, this.ref, this.date});
  factory _ParsedFields.fromJson(Map<String, dynamic> json) => _$ParsedFieldsFromJson(json);

@override@JsonKey() final  String kind;
@override@JsonKey() final  num confidence;
@override final  String? type;
@override final  int? amount;
@override final  String? last4;
@override final  String? merchant;
@override final  String? ref;
@override final  String? date;

/// Create a copy of ParsedFields
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ParsedFieldsCopyWith<_ParsedFields> get copyWith => __$ParsedFieldsCopyWithImpl<_ParsedFields>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ParsedFieldsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ParsedFields&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.confidence, confidence) || other.confidence == confidence)&&(identical(other.type, type) || other.type == type)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.last4, last4) || other.last4 == last4)&&(identical(other.merchant, merchant) || other.merchant == merchant)&&(identical(other.ref, ref) || other.ref == ref)&&(identical(other.date, date) || other.date == date));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,kind,confidence,type,amount,last4,merchant,ref,date);
}

@override
String toString() {
    return 'ParsedFields(kind: $kind, confidence: $confidence, type: $type, amount: $amount, last4: $last4, merchant: $merchant, ref: $ref, date: $date)';
}


}

/// @nodoc
abstract mixin class _$ParsedFieldsCopyWith<$Res> implements $ParsedFieldsCopyWith<$Res> {
  factory _$ParsedFieldsCopyWith(_ParsedFields value, $Res Function(_ParsedFields) _then) = __$ParsedFieldsCopyWithImpl;
@override @useResult
$Res call({
 String kind, num confidence, String? type, int? amount, String? last4, String? merchant, String? ref, String? date
});




}
/// @nodoc
class __$ParsedFieldsCopyWithImpl<$Res>
    implements _$ParsedFieldsCopyWith<$Res> {
  __$ParsedFieldsCopyWithImpl(this._self, this._then);

  final _ParsedFields _self;
  final $Res Function(_ParsedFields) _then;

/// Create a copy of ParsedFields
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? kind = null,Object? confidence = null,Object? type = freezed,Object? amount = freezed,Object? last4 = freezed,Object? merchant = freezed,Object? ref = freezed,Object? date = freezed,}) {
  return _then(_ParsedFields(
kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,confidence: null == confidence ? _self.confidence : confidence // ignore: cast_nullable_to_non_nullable
as num,type: freezed == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String?,amount: freezed == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int?,last4: freezed == last4 ? _self.last4 : last4 // ignore: cast_nullable_to_non_nullable
as String?,merchant: freezed == merchant ? _self.merchant : merchant // ignore: cast_nullable_to_non_nullable
as String?,ref: freezed == ref ? _self.ref : ref // ignore: cast_nullable_to_non_nullable
as String?,date: freezed == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$Capture {

 String get id; String get channel; SourceInfo get source; String? get sender; String? get packageName; DateTime get receivedAt; String? get text; List<String> get alsoSeenIn; ParsedFields get parsed; String get outcome; String? get reason; String get status; String get role; String? get transactionId; String? get duplicateOfId; DateTime? get createdAt; ReviewTransaction? get relatedTransaction; String? get suggestedAccountId;
/// Create a copy of Capture
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CaptureCopyWith<Capture> get copyWith => _$CaptureCopyWithImpl<Capture>(this as Capture, _$identity);

  /// Serializes this Capture to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Capture;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Capture&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.channel, _this.channel) || other.channel == _this.channel)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.sender, _this.sender) || other.sender == _this.sender)&&(identical(other.packageName, _this.packageName) || other.packageName == _this.packageName)&&(identical(other.receivedAt, _this.receivedAt) || other.receivedAt == _this.receivedAt)&&(identical(other.text, _this.text) || other.text == _this.text)&&const DeepCollectionEquality().equals(other.alsoSeenIn, _this.alsoSeenIn)&&(identical(other.parsed, _this.parsed) || other.parsed == _this.parsed)&&(identical(other.outcome, _this.outcome) || other.outcome == _this.outcome)&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.role, _this.role) || other.role == _this.role)&&(identical(other.transactionId, _this.transactionId) || other.transactionId == _this.transactionId)&&(identical(other.duplicateOfId, _this.duplicateOfId) || other.duplicateOfId == _this.duplicateOfId)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.relatedTransaction, _this.relatedTransaction) || other.relatedTransaction == _this.relatedTransaction)&&(identical(other.suggestedAccountId, _this.suggestedAccountId) || other.suggestedAccountId == _this.suggestedAccountId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Capture;
  return Object.hash(runtimeType,_this.id,_this.channel,_this.source,_this.sender,_this.packageName,_this.receivedAt,_this.text,const DeepCollectionEquality().hash(_this.alsoSeenIn),_this.parsed,_this.outcome,_this.reason,_this.status,_this.role,_this.transactionId,_this.duplicateOfId,_this.createdAt,_this.relatedTransaction,_this.suggestedAccountId);
}

@override
String toString() {
  final _this = this as Capture;
  return 'Capture(id: ${_this.id}, channel: ${_this.channel}, source: ${_this.source}, sender: ${_this.sender}, packageName: ${_this.packageName}, receivedAt: ${_this.receivedAt}, text: ${_this.text}, alsoSeenIn: ${_this.alsoSeenIn}, parsed: ${_this.parsed}, outcome: ${_this.outcome}, reason: ${_this.reason}, status: ${_this.status}, role: ${_this.role}, transactionId: ${_this.transactionId}, duplicateOfId: ${_this.duplicateOfId}, createdAt: ${_this.createdAt}, relatedTransaction: ${_this.relatedTransaction}, suggestedAccountId: ${_this.suggestedAccountId})';
}


}

/// @nodoc
abstract mixin class $CaptureCopyWith<$Res>  {
  factory $CaptureCopyWith(Capture value, $Res Function(Capture) _then) = _$CaptureCopyWithImpl;
@useResult
$Res call({
 String id, String channel, SourceInfo source, String? sender, String? packageName, DateTime receivedAt, String? text, List<String> alsoSeenIn, ParsedFields parsed, String outcome, String? reason, String status, String role, String? transactionId, String? duplicateOfId, DateTime? createdAt, ReviewTransaction? relatedTransaction, String? suggestedAccountId
});


$SourceInfoCopyWith<$Res> get source;$ParsedFieldsCopyWith<$Res> get parsed;$ReviewTransactionCopyWith<$Res>? get relatedTransaction;

}
/// @nodoc
class _$CaptureCopyWithImpl<$Res>
    implements $CaptureCopyWith<$Res> {
  _$CaptureCopyWithImpl(this._self, this._then);

  final Capture _self;
  final $Res Function(Capture) _then;

/// Create a copy of Capture
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? channel = null,Object? source = null,Object? sender = freezed,Object? packageName = freezed,Object? receivedAt = null,Object? text = freezed,Object? alsoSeenIn = null,Object? parsed = null,Object? outcome = null,Object? reason = freezed,Object? status = null,Object? role = null,Object? transactionId = freezed,Object? duplicateOfId = freezed,Object? createdAt = freezed,Object? relatedTransaction = freezed,Object? suggestedAccountId = freezed,}) {
  return _then(Capture(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,channel: null == channel ? _self.channel : channel // ignore: cast_nullable_to_non_nullable
as String,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as SourceInfo,sender: freezed == sender ? _self.sender : sender // ignore: cast_nullable_to_non_nullable
as String?,packageName: freezed == packageName ? _self.packageName : packageName // ignore: cast_nullable_to_non_nullable
as String?,receivedAt: null == receivedAt ? _self.receivedAt : receivedAt // ignore: cast_nullable_to_non_nullable
as DateTime,text: freezed == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String?,alsoSeenIn: null == alsoSeenIn ? _self.alsoSeenIn : alsoSeenIn // ignore: cast_nullable_to_non_nullable
as List<String>,parsed: null == parsed ? _self.parsed : parsed // ignore: cast_nullable_to_non_nullable
as ParsedFields,outcome: null == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as String,reason: freezed == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String?,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,transactionId: freezed == transactionId ? _self.transactionId : transactionId // ignore: cast_nullable_to_non_nullable
as String?,duplicateOfId: freezed == duplicateOfId ? _self.duplicateOfId : duplicateOfId // ignore: cast_nullable_to_non_nullable
as String?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,relatedTransaction: freezed == relatedTransaction ? _self.relatedTransaction : relatedTransaction // ignore: cast_nullable_to_non_nullable
as ReviewTransaction?,suggestedAccountId: freezed == suggestedAccountId ? _self.suggestedAccountId : suggestedAccountId // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}
/// Create a copy of Capture
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SourceInfoCopyWith<$Res> get source {
  
  return $SourceInfoCopyWith<$Res>(_self.source, (value) {
    return _then(_self.copyWith(source: value));
  });
}/// Create a copy of Capture
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ParsedFieldsCopyWith<$Res> get parsed {
  
  return $ParsedFieldsCopyWith<$Res>(_self.parsed, (value) {
    return _then(_self.copyWith(parsed: value));
  });
}/// Create a copy of Capture
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReviewTransactionCopyWith<$Res>? get relatedTransaction {
    if (_self.relatedTransaction == null) {
    return null;
  }

  return $ReviewTransactionCopyWith<$Res>(_self.relatedTransaction!, (value) {
    return _then(_self.copyWith(relatedTransaction: value));
  });
}
}


/// Adds pattern-matching-related methods to [Capture].
extension CapturePatterns on Capture {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Capture value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Capture() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Capture value)  $default,){
final _that = this;
switch (_that) {
case _Capture():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Capture value)?  $default,){
final _that = this;
switch (_that) {
case _Capture() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String channel,  SourceInfo source,  String? sender,  String? packageName,  DateTime receivedAt,  String? text,  List<String> alsoSeenIn,  ParsedFields parsed,  String outcome,  String? reason,  String status,  String role,  String? transactionId,  String? duplicateOfId,  DateTime? createdAt,  ReviewTransaction? relatedTransaction,  String? suggestedAccountId)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Capture() when $default != null:
return $default(_that.id,_that.channel,_that.source,_that.sender,_that.packageName,_that.receivedAt,_that.text,_that.alsoSeenIn,_that.parsed,_that.outcome,_that.reason,_that.status,_that.role,_that.transactionId,_that.duplicateOfId,_that.createdAt,_that.relatedTransaction,_that.suggestedAccountId);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String channel,  SourceInfo source,  String? sender,  String? packageName,  DateTime receivedAt,  String? text,  List<String> alsoSeenIn,  ParsedFields parsed,  String outcome,  String? reason,  String status,  String role,  String? transactionId,  String? duplicateOfId,  DateTime? createdAt,  ReviewTransaction? relatedTransaction,  String? suggestedAccountId)  $default,) {final _that = this;
switch (_that) {
case _Capture():
return $default(_that.id,_that.channel,_that.source,_that.sender,_that.packageName,_that.receivedAt,_that.text,_that.alsoSeenIn,_that.parsed,_that.outcome,_that.reason,_that.status,_that.role,_that.transactionId,_that.duplicateOfId,_that.createdAt,_that.relatedTransaction,_that.suggestedAccountId);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String channel,  SourceInfo source,  String? sender,  String? packageName,  DateTime receivedAt,  String? text,  List<String> alsoSeenIn,  ParsedFields parsed,  String outcome,  String? reason,  String status,  String role,  String? transactionId,  String? duplicateOfId,  DateTime? createdAt,  ReviewTransaction? relatedTransaction,  String? suggestedAccountId)?  $default,) {final _that = this;
switch (_that) {
case _Capture() when $default != null:
return $default(_that.id,_that.channel,_that.source,_that.sender,_that.packageName,_that.receivedAt,_that.text,_that.alsoSeenIn,_that.parsed,_that.outcome,_that.reason,_that.status,_that.role,_that.transactionId,_that.duplicateOfId,_that.createdAt,_that.relatedTransaction,_that.suggestedAccountId);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Capture implements Capture {
  const _Capture({required this.id, required this.channel, required this.source, this.sender, this.packageName, required this.receivedAt, this.text,  List<String> alsoSeenIn = const <String>[], this.parsed = const ParsedFields(), required this.outcome, this.reason, required this.status, this.role = 'primary', this.transactionId, this.duplicateOfId, this.createdAt, this.relatedTransaction, this.suggestedAccountId}): _alsoSeenIn = alsoSeenIn;
  factory _Capture.fromJson(Map<String, dynamic> json) => _$CaptureFromJson(json);

@override final  String id;
@override final  String channel;
@override final  SourceInfo source;
@override final  String? sender;
@override final  String? packageName;
@override final  DateTime receivedAt;
@override final  String? text;
 final  List<String> _alsoSeenIn;
@override@JsonKey() List<String> get alsoSeenIn {
  if (_alsoSeenIn is EqualUnmodifiableListView) return _alsoSeenIn;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_alsoSeenIn);
}

@override@JsonKey() final  ParsedFields parsed;
@override final  String outcome;
@override final  String? reason;
@override final  String status;
@override@JsonKey() final  String role;
@override final  String? transactionId;
@override final  String? duplicateOfId;
@override final  DateTime? createdAt;
@override final  ReviewTransaction? relatedTransaction;
@override final  String? suggestedAccountId;

/// Create a copy of Capture
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CaptureCopyWith<_Capture> get copyWith => __$CaptureCopyWithImpl<_Capture>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CaptureToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Capture&&(identical(other.id, id) || other.id == id)&&(identical(other.channel, channel) || other.channel == channel)&&(identical(other.source, source) || other.source == source)&&(identical(other.sender, sender) || other.sender == sender)&&(identical(other.packageName, packageName) || other.packageName == packageName)&&(identical(other.receivedAt, receivedAt) || other.receivedAt == receivedAt)&&(identical(other.text, text) || other.text == text)&&const DeepCollectionEquality().equals(other.alsoSeenIn, _alsoSeenIn)&&(identical(other.parsed, parsed) || other.parsed == parsed)&&(identical(other.outcome, outcome) || other.outcome == outcome)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.status, status) || other.status == status)&&(identical(other.role, role) || other.role == role)&&(identical(other.transactionId, transactionId) || other.transactionId == transactionId)&&(identical(other.duplicateOfId, duplicateOfId) || other.duplicateOfId == duplicateOfId)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.relatedTransaction, relatedTransaction) || other.relatedTransaction == relatedTransaction)&&(identical(other.suggestedAccountId, suggestedAccountId) || other.suggestedAccountId == suggestedAccountId));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,channel,source,sender,packageName,receivedAt,text,const DeepCollectionEquality().hash(_alsoSeenIn),parsed,outcome,reason,status,role,transactionId,duplicateOfId,createdAt,relatedTransaction,suggestedAccountId);
}

@override
String toString() {
    return 'Capture(id: $id, channel: $channel, source: $source, sender: $sender, packageName: $packageName, receivedAt: $receivedAt, text: $text, alsoSeenIn: $alsoSeenIn, parsed: $parsed, outcome: $outcome, reason: $reason, status: $status, role: $role, transactionId: $transactionId, duplicateOfId: $duplicateOfId, createdAt: $createdAt, relatedTransaction: $relatedTransaction, suggestedAccountId: $suggestedAccountId)';
}


}

/// @nodoc
abstract mixin class _$CaptureCopyWith<$Res> implements $CaptureCopyWith<$Res> {
  factory _$CaptureCopyWith(_Capture value, $Res Function(_Capture) _then) = __$CaptureCopyWithImpl;
@override @useResult
$Res call({
 String id, String channel, SourceInfo source, String? sender, String? packageName, DateTime receivedAt, String? text, List<String> alsoSeenIn, ParsedFields parsed, String outcome, String? reason, String status, String role, String? transactionId, String? duplicateOfId, DateTime? createdAt, ReviewTransaction? relatedTransaction, String? suggestedAccountId
});


@override $SourceInfoCopyWith<$Res> get source;@override $ParsedFieldsCopyWith<$Res> get parsed;@override $ReviewTransactionCopyWith<$Res>? get relatedTransaction;

}
/// @nodoc
class __$CaptureCopyWithImpl<$Res>
    implements _$CaptureCopyWith<$Res> {
  __$CaptureCopyWithImpl(this._self, this._then);

  final _Capture _self;
  final $Res Function(_Capture) _then;

/// Create a copy of Capture
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? channel = null,Object? source = null,Object? sender = freezed,Object? packageName = freezed,Object? receivedAt = null,Object? text = freezed,Object? alsoSeenIn = null,Object? parsed = null,Object? outcome = null,Object? reason = freezed,Object? status = null,Object? role = null,Object? transactionId = freezed,Object? duplicateOfId = freezed,Object? createdAt = freezed,Object? relatedTransaction = freezed,Object? suggestedAccountId = freezed,}) {
  return _then(_Capture(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,channel: null == channel ? _self.channel : channel // ignore: cast_nullable_to_non_nullable
as String,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as SourceInfo,sender: freezed == sender ? _self.sender : sender // ignore: cast_nullable_to_non_nullable
as String?,packageName: freezed == packageName ? _self.packageName : packageName // ignore: cast_nullable_to_non_nullable
as String?,receivedAt: null == receivedAt ? _self.receivedAt : receivedAt // ignore: cast_nullable_to_non_nullable
as DateTime,text: freezed == text ? _self.text : text // ignore: cast_nullable_to_non_nullable
as String?,alsoSeenIn: null == alsoSeenIn ? _self._alsoSeenIn : alsoSeenIn // ignore: cast_nullable_to_non_nullable
as List<String>,parsed: null == parsed ? _self.parsed : parsed // ignore: cast_nullable_to_non_nullable
as ParsedFields,outcome: null == outcome ? _self.outcome : outcome // ignore: cast_nullable_to_non_nullable
as String,reason: freezed == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String?,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as String,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,transactionId: freezed == transactionId ? _self.transactionId : transactionId // ignore: cast_nullable_to_non_nullable
as String?,duplicateOfId: freezed == duplicateOfId ? _self.duplicateOfId : duplicateOfId // ignore: cast_nullable_to_non_nullable
as String?,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,relatedTransaction: freezed == relatedTransaction ? _self.relatedTransaction : relatedTransaction // ignore: cast_nullable_to_non_nullable
as ReviewTransaction?,suggestedAccountId: freezed == suggestedAccountId ? _self.suggestedAccountId : suggestedAccountId // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

/// Create a copy of Capture
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SourceInfoCopyWith<$Res> get source {
  
  return $SourceInfoCopyWith<$Res>(_self.source, (value) {
    return _then(_self.copyWith(source: value));
  });
}/// Create a copy of Capture
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ParsedFieldsCopyWith<$Res> get parsed {
  
  return $ParsedFieldsCopyWith<$Res>(_self.parsed, (value) {
    return _then(_self.copyWith(parsed: value));
  });
}/// Create a copy of Capture
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReviewTransactionCopyWith<$Res>? get relatedTransaction {
    if (_self.relatedTransaction == null) {
    return null;
  }

  return $ReviewTransactionCopyWith<$Res>(_self.relatedTransaction!, (value) {
    return _then(_self.copyWith(relatedTransaction: value));
  });
}
}


/// @nodoc
mixin _$RefundOriginal {

 String get id; String get accountId; String? get accountName; int get amount; String get currency; String get category; String get description; DateTime get date;
/// Create a copy of RefundOriginal
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$RefundOriginalCopyWith<RefundOriginal> get copyWith => _$RefundOriginalCopyWithImpl<RefundOriginal>(this as RefundOriginal, _$identity);

  /// Serializes this RefundOriginal to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as RefundOriginal;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is RefundOriginal&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.accountId, _this.accountId) || other.accountId == _this.accountId)&&(identical(other.accountName, _this.accountName) || other.accountName == _this.accountName)&&(identical(other.amount, _this.amount) || other.amount == _this.amount)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.date, _this.date) || other.date == _this.date));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as RefundOriginal;
  return Object.hash(runtimeType,_this.id,_this.accountId,_this.accountName,_this.amount,_this.currency,_this.category,_this.description,_this.date);
}

@override
String toString() {
  final _this = this as RefundOriginal;
  return 'RefundOriginal(id: ${_this.id}, accountId: ${_this.accountId}, accountName: ${_this.accountName}, amount: ${_this.amount}, currency: ${_this.currency}, category: ${_this.category}, description: ${_this.description}, date: ${_this.date})';
}


}

/// @nodoc
abstract mixin class $RefundOriginalCopyWith<$Res>  {
  factory $RefundOriginalCopyWith(RefundOriginal value, $Res Function(RefundOriginal) _then) = _$RefundOriginalCopyWithImpl;
@useResult
$Res call({
 String id, String accountId, String? accountName, int amount, String currency, String category, String description, DateTime date
});




}
/// @nodoc
class _$RefundOriginalCopyWithImpl<$Res>
    implements $RefundOriginalCopyWith<$Res> {
  _$RefundOriginalCopyWithImpl(this._self, this._then);

  final RefundOriginal _self;
  final $Res Function(RefundOriginal) _then;

/// Create a copy of RefundOriginal
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? accountId = null,Object? accountName = freezed,Object? amount = null,Object? currency = null,Object? category = null,Object? description = null,Object? date = null,}) {
  return _then(RefundOriginal(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,accountId: null == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String,accountName: freezed == accountName ? _self.accountName : accountName // ignore: cast_nullable_to_non_nullable
as String?,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [RefundOriginal].
extension RefundOriginalPatterns on RefundOriginal {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _RefundOriginal value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _RefundOriginal() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _RefundOriginal value)  $default,){
final _that = this;
switch (_that) {
case _RefundOriginal():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _RefundOriginal value)?  $default,){
final _that = this;
switch (_that) {
case _RefundOriginal() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String accountId,  String? accountName,  int amount,  String currency,  String category,  String description,  DateTime date)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _RefundOriginal() when $default != null:
return $default(_that.id,_that.accountId,_that.accountName,_that.amount,_that.currency,_that.category,_that.description,_that.date);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String accountId,  String? accountName,  int amount,  String currency,  String category,  String description,  DateTime date)  $default,) {final _that = this;
switch (_that) {
case _RefundOriginal():
return $default(_that.id,_that.accountId,_that.accountName,_that.amount,_that.currency,_that.category,_that.description,_that.date);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String accountId,  String? accountName,  int amount,  String currency,  String category,  String description,  DateTime date)?  $default,) {final _that = this;
switch (_that) {
case _RefundOriginal() when $default != null:
return $default(_that.id,_that.accountId,_that.accountName,_that.amount,_that.currency,_that.category,_that.description,_that.date);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _RefundOriginal implements RefundOriginal {
  const _RefundOriginal({required this.id, required this.accountId, this.accountName, required this.amount, this.currency = 'INR', this.category = 'other', this.description = '', required this.date});
  factory _RefundOriginal.fromJson(Map<String, dynamic> json) => _$RefundOriginalFromJson(json);

@override final  String id;
@override final  String accountId;
@override final  String? accountName;
@override final  int amount;
@override@JsonKey() final  String currency;
@override@JsonKey() final  String category;
@override@JsonKey() final  String description;
@override final  DateTime date;

/// Create a copy of RefundOriginal
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$RefundOriginalCopyWith<_RefundOriginal> get copyWith => __$RefundOriginalCopyWithImpl<_RefundOriginal>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$RefundOriginalToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _RefundOriginal&&(identical(other.id, id) || other.id == id)&&(identical(other.accountId, accountId) || other.accountId == accountId)&&(identical(other.accountName, accountName) || other.accountName == accountName)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.category, category) || other.category == category)&&(identical(other.description, description) || other.description == description)&&(identical(other.date, date) || other.date == date));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,accountId,accountName,amount,currency,category,description,date);
}

@override
String toString() {
    return 'RefundOriginal(id: $id, accountId: $accountId, accountName: $accountName, amount: $amount, currency: $currency, category: $category, description: $description, date: $date)';
}


}

/// @nodoc
abstract mixin class _$RefundOriginalCopyWith<$Res> implements $RefundOriginalCopyWith<$Res> {
  factory _$RefundOriginalCopyWith(_RefundOriginal value, $Res Function(_RefundOriginal) _then) = __$RefundOriginalCopyWithImpl;
@override @useResult
$Res call({
 String id, String accountId, String? accountName, int amount, String currency, String category, String description, DateTime date
});




}
/// @nodoc
class __$RefundOriginalCopyWithImpl<$Res>
    implements _$RefundOriginalCopyWith<$Res> {
  __$RefundOriginalCopyWithImpl(this._self, this._then);

  final _RefundOriginal _self;
  final $Res Function(_RefundOriginal) _then;

/// Create a copy of RefundOriginal
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? accountId = null,Object? accountName = freezed,Object? amount = null,Object? currency = null,Object? category = null,Object? description = null,Object? date = null,}) {
  return _then(_RefundOriginal(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,accountId: null == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String,accountName: freezed == accountName ? _self.accountName : accountName // ignore: cast_nullable_to_non_nullable
as String?,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}


/// @nodoc
mixin _$ReviewTransaction {

 String get id; String get accountId; String? get accountName; String get type; int get amount; String get currency; String get category; String get description; DateTime get date; String get source; SourceInfo get sourceInfo; String? get reviewStatus; bool get isDeleted; Capture? get sourceCapture; List<Capture> get alsoSeenIn; RefundOriginal? get refundSuggestion;
/// Create a copy of ReviewTransaction
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ReviewTransactionCopyWith<ReviewTransaction> get copyWith => _$ReviewTransactionCopyWithImpl<ReviewTransaction>(this as ReviewTransaction, _$identity);

  /// Serializes this ReviewTransaction to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ReviewTransaction;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ReviewTransaction&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.accountId, _this.accountId) || other.accountId == _this.accountId)&&(identical(other.accountName, _this.accountName) || other.accountName == _this.accountName)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.amount, _this.amount) || other.amount == _this.amount)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.date, _this.date) || other.date == _this.date)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.sourceInfo, _this.sourceInfo) || other.sourceInfo == _this.sourceInfo)&&(identical(other.reviewStatus, _this.reviewStatus) || other.reviewStatus == _this.reviewStatus)&&(identical(other.isDeleted, _this.isDeleted) || other.isDeleted == _this.isDeleted)&&(identical(other.sourceCapture, _this.sourceCapture) || other.sourceCapture == _this.sourceCapture)&&const DeepCollectionEquality().equals(other.alsoSeenIn, _this.alsoSeenIn)&&(identical(other.refundSuggestion, _this.refundSuggestion) || other.refundSuggestion == _this.refundSuggestion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ReviewTransaction;
  return Object.hash(runtimeType,_this.id,_this.accountId,_this.accountName,_this.type,_this.amount,_this.currency,_this.category,_this.description,_this.date,_this.source,_this.sourceInfo,_this.reviewStatus,_this.isDeleted,_this.sourceCapture,const DeepCollectionEquality().hash(_this.alsoSeenIn),_this.refundSuggestion);
}

@override
String toString() {
  final _this = this as ReviewTransaction;
  return 'ReviewTransaction(id: ${_this.id}, accountId: ${_this.accountId}, accountName: ${_this.accountName}, type: ${_this.type}, amount: ${_this.amount}, currency: ${_this.currency}, category: ${_this.category}, description: ${_this.description}, date: ${_this.date}, source: ${_this.source}, sourceInfo: ${_this.sourceInfo}, reviewStatus: ${_this.reviewStatus}, isDeleted: ${_this.isDeleted}, sourceCapture: ${_this.sourceCapture}, alsoSeenIn: ${_this.alsoSeenIn}, refundSuggestion: ${_this.refundSuggestion})';
}


}

/// @nodoc
abstract mixin class $ReviewTransactionCopyWith<$Res>  {
  factory $ReviewTransactionCopyWith(ReviewTransaction value, $Res Function(ReviewTransaction) _then) = _$ReviewTransactionCopyWithImpl;
@useResult
$Res call({
 String id, String accountId, String? accountName, String type, int amount, String currency, String category, String description, DateTime date, String source, SourceInfo sourceInfo, String? reviewStatus, bool isDeleted, Capture? sourceCapture, List<Capture> alsoSeenIn, RefundOriginal? refundSuggestion
});


$SourceInfoCopyWith<$Res> get sourceInfo;$CaptureCopyWith<$Res>? get sourceCapture;$RefundOriginalCopyWith<$Res>? get refundSuggestion;

}
/// @nodoc
class _$ReviewTransactionCopyWithImpl<$Res>
    implements $ReviewTransactionCopyWith<$Res> {
  _$ReviewTransactionCopyWithImpl(this._self, this._then);

  final ReviewTransaction _self;
  final $Res Function(ReviewTransaction) _then;

/// Create a copy of ReviewTransaction
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? accountId = null,Object? accountName = freezed,Object? type = null,Object? amount = null,Object? currency = null,Object? category = null,Object? description = null,Object? date = null,Object? source = null,Object? sourceInfo = null,Object? reviewStatus = freezed,Object? isDeleted = null,Object? sourceCapture = freezed,Object? alsoSeenIn = null,Object? refundSuggestion = freezed,}) {
  return _then(ReviewTransaction(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,accountId: null == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String,accountName: freezed == accountName ? _self.accountName : accountName // ignore: cast_nullable_to_non_nullable
as String?,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as DateTime,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,sourceInfo: null == sourceInfo ? _self.sourceInfo : sourceInfo // ignore: cast_nullable_to_non_nullable
as SourceInfo,reviewStatus: freezed == reviewStatus ? _self.reviewStatus : reviewStatus // ignore: cast_nullable_to_non_nullable
as String?,isDeleted: null == isDeleted ? _self.isDeleted : isDeleted // ignore: cast_nullable_to_non_nullable
as bool,sourceCapture: freezed == sourceCapture ? _self.sourceCapture : sourceCapture // ignore: cast_nullable_to_non_nullable
as Capture?,alsoSeenIn: null == alsoSeenIn ? _self.alsoSeenIn : alsoSeenIn // ignore: cast_nullable_to_non_nullable
as List<Capture>,refundSuggestion: freezed == refundSuggestion ? _self.refundSuggestion : refundSuggestion // ignore: cast_nullable_to_non_nullable
as RefundOriginal?,
  ));
}
/// Create a copy of ReviewTransaction
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SourceInfoCopyWith<$Res> get sourceInfo {
  
  return $SourceInfoCopyWith<$Res>(_self.sourceInfo, (value) {
    return _then(_self.copyWith(sourceInfo: value));
  });
}/// Create a copy of ReviewTransaction
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CaptureCopyWith<$Res>? get sourceCapture {
    if (_self.sourceCapture == null) {
    return null;
  }

  return $CaptureCopyWith<$Res>(_self.sourceCapture!, (value) {
    return _then(_self.copyWith(sourceCapture: value));
  });
}/// Create a copy of ReviewTransaction
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$RefundOriginalCopyWith<$Res>? get refundSuggestion {
    if (_self.refundSuggestion == null) {
    return null;
  }

  return $RefundOriginalCopyWith<$Res>(_self.refundSuggestion!, (value) {
    return _then(_self.copyWith(refundSuggestion: value));
  });
}
}


/// Adds pattern-matching-related methods to [ReviewTransaction].
extension ReviewTransactionPatterns on ReviewTransaction {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ReviewTransaction value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ReviewTransaction() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ReviewTransaction value)  $default,){
final _that = this;
switch (_that) {
case _ReviewTransaction():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ReviewTransaction value)?  $default,){
final _that = this;
switch (_that) {
case _ReviewTransaction() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String accountId,  String? accountName,  String type,  int amount,  String currency,  String category,  String description,  DateTime date,  String source,  SourceInfo sourceInfo,  String? reviewStatus,  bool isDeleted,  Capture? sourceCapture,  List<Capture> alsoSeenIn,  RefundOriginal? refundSuggestion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ReviewTransaction() when $default != null:
return $default(_that.id,_that.accountId,_that.accountName,_that.type,_that.amount,_that.currency,_that.category,_that.description,_that.date,_that.source,_that.sourceInfo,_that.reviewStatus,_that.isDeleted,_that.sourceCapture,_that.alsoSeenIn,_that.refundSuggestion);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String accountId,  String? accountName,  String type,  int amount,  String currency,  String category,  String description,  DateTime date,  String source,  SourceInfo sourceInfo,  String? reviewStatus,  bool isDeleted,  Capture? sourceCapture,  List<Capture> alsoSeenIn,  RefundOriginal? refundSuggestion)  $default,) {final _that = this;
switch (_that) {
case _ReviewTransaction():
return $default(_that.id,_that.accountId,_that.accountName,_that.type,_that.amount,_that.currency,_that.category,_that.description,_that.date,_that.source,_that.sourceInfo,_that.reviewStatus,_that.isDeleted,_that.sourceCapture,_that.alsoSeenIn,_that.refundSuggestion);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String accountId,  String? accountName,  String type,  int amount,  String currency,  String category,  String description,  DateTime date,  String source,  SourceInfo sourceInfo,  String? reviewStatus,  bool isDeleted,  Capture? sourceCapture,  List<Capture> alsoSeenIn,  RefundOriginal? refundSuggestion)?  $default,) {final _that = this;
switch (_that) {
case _ReviewTransaction() when $default != null:
return $default(_that.id,_that.accountId,_that.accountName,_that.type,_that.amount,_that.currency,_that.category,_that.description,_that.date,_that.source,_that.sourceInfo,_that.reviewStatus,_that.isDeleted,_that.sourceCapture,_that.alsoSeenIn,_that.refundSuggestion);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ReviewTransaction implements ReviewTransaction {
  const _ReviewTransaction({required this.id, required this.accountId, this.accountName, required this.type, required this.amount, this.currency = 'INR', required this.category, this.description = '', required this.date, this.source = 'manual', required this.sourceInfo, this.reviewStatus, this.isDeleted = false, this.sourceCapture,  List<Capture> alsoSeenIn = const <Capture>[], this.refundSuggestion}): _alsoSeenIn = alsoSeenIn;
  factory _ReviewTransaction.fromJson(Map<String, dynamic> json) => _$ReviewTransactionFromJson(json);

@override final  String id;
@override final  String accountId;
@override final  String? accountName;
@override final  String type;
@override final  int amount;
@override@JsonKey() final  String currency;
@override final  String category;
@override@JsonKey() final  String description;
@override final  DateTime date;
@override@JsonKey() final  String source;
@override final  SourceInfo sourceInfo;
@override final  String? reviewStatus;
@override@JsonKey() final  bool isDeleted;
@override final  Capture? sourceCapture;
 final  List<Capture> _alsoSeenIn;
@override@JsonKey() List<Capture> get alsoSeenIn {
  if (_alsoSeenIn is EqualUnmodifiableListView) return _alsoSeenIn;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_alsoSeenIn);
}

@override final  RefundOriginal? refundSuggestion;

/// Create a copy of ReviewTransaction
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ReviewTransactionCopyWith<_ReviewTransaction> get copyWith => __$ReviewTransactionCopyWithImpl<_ReviewTransaction>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ReviewTransactionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ReviewTransaction&&(identical(other.id, id) || other.id == id)&&(identical(other.accountId, accountId) || other.accountId == accountId)&&(identical(other.accountName, accountName) || other.accountName == accountName)&&(identical(other.type, type) || other.type == type)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.category, category) || other.category == category)&&(identical(other.description, description) || other.description == description)&&(identical(other.date, date) || other.date == date)&&(identical(other.source, source) || other.source == source)&&(identical(other.sourceInfo, sourceInfo) || other.sourceInfo == sourceInfo)&&(identical(other.reviewStatus, reviewStatus) || other.reviewStatus == reviewStatus)&&(identical(other.isDeleted, isDeleted) || other.isDeleted == isDeleted)&&(identical(other.sourceCapture, sourceCapture) || other.sourceCapture == sourceCapture)&&const DeepCollectionEquality().equals(other.alsoSeenIn, _alsoSeenIn)&&(identical(other.refundSuggestion, refundSuggestion) || other.refundSuggestion == refundSuggestion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,accountId,accountName,type,amount,currency,category,description,date,source,sourceInfo,reviewStatus,isDeleted,sourceCapture,const DeepCollectionEquality().hash(_alsoSeenIn),refundSuggestion);
}

@override
String toString() {
    return 'ReviewTransaction(id: $id, accountId: $accountId, accountName: $accountName, type: $type, amount: $amount, currency: $currency, category: $category, description: $description, date: $date, source: $source, sourceInfo: $sourceInfo, reviewStatus: $reviewStatus, isDeleted: $isDeleted, sourceCapture: $sourceCapture, alsoSeenIn: $alsoSeenIn, refundSuggestion: $refundSuggestion)';
}


}

/// @nodoc
abstract mixin class _$ReviewTransactionCopyWith<$Res> implements $ReviewTransactionCopyWith<$Res> {
  factory _$ReviewTransactionCopyWith(_ReviewTransaction value, $Res Function(_ReviewTransaction) _then) = __$ReviewTransactionCopyWithImpl;
@override @useResult
$Res call({
 String id, String accountId, String? accountName, String type, int amount, String currency, String category, String description, DateTime date, String source, SourceInfo sourceInfo, String? reviewStatus, bool isDeleted, Capture? sourceCapture, List<Capture> alsoSeenIn, RefundOriginal? refundSuggestion
});


@override $SourceInfoCopyWith<$Res> get sourceInfo;@override $CaptureCopyWith<$Res>? get sourceCapture;@override $RefundOriginalCopyWith<$Res>? get refundSuggestion;

}
/// @nodoc
class __$ReviewTransactionCopyWithImpl<$Res>
    implements _$ReviewTransactionCopyWith<$Res> {
  __$ReviewTransactionCopyWithImpl(this._self, this._then);

  final _ReviewTransaction _self;
  final $Res Function(_ReviewTransaction) _then;

/// Create a copy of ReviewTransaction
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? accountId = null,Object? accountName = freezed,Object? type = null,Object? amount = null,Object? currency = null,Object? category = null,Object? description = null,Object? date = null,Object? source = null,Object? sourceInfo = null,Object? reviewStatus = freezed,Object? isDeleted = null,Object? sourceCapture = freezed,Object? alsoSeenIn = null,Object? refundSuggestion = freezed,}) {
  return _then(_ReviewTransaction(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,accountId: null == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String,accountName: freezed == accountName ? _self.accountName : accountName // ignore: cast_nullable_to_non_nullable
as String?,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as DateTime,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,sourceInfo: null == sourceInfo ? _self.sourceInfo : sourceInfo // ignore: cast_nullable_to_non_nullable
as SourceInfo,reviewStatus: freezed == reviewStatus ? _self.reviewStatus : reviewStatus // ignore: cast_nullable_to_non_nullable
as String?,isDeleted: null == isDeleted ? _self.isDeleted : isDeleted // ignore: cast_nullable_to_non_nullable
as bool,sourceCapture: freezed == sourceCapture ? _self.sourceCapture : sourceCapture // ignore: cast_nullable_to_non_nullable
as Capture?,alsoSeenIn: null == alsoSeenIn ? _self._alsoSeenIn : alsoSeenIn // ignore: cast_nullable_to_non_nullable
as List<Capture>,refundSuggestion: freezed == refundSuggestion ? _self.refundSuggestion : refundSuggestion // ignore: cast_nullable_to_non_nullable
as RefundOriginal?,
  ));
}

/// Create a copy of ReviewTransaction
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SourceInfoCopyWith<$Res> get sourceInfo {
  
  return $SourceInfoCopyWith<$Res>(_self.sourceInfo, (value) {
    return _then(_self.copyWith(sourceInfo: value));
  });
}/// Create a copy of ReviewTransaction
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CaptureCopyWith<$Res>? get sourceCapture {
    if (_self.sourceCapture == null) {
    return null;
  }

  return $CaptureCopyWith<$Res>(_self.sourceCapture!, (value) {
    return _then(_self.copyWith(sourceCapture: value));
  });
}/// Create a copy of ReviewTransaction
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$RefundOriginalCopyWith<$Res>? get refundSuggestion {
    if (_self.refundSuggestion == null) {
    return null;
  }

  return $RefundOriginalCopyWith<$Res>(_self.refundSuggestion!, (value) {
    return _then(_self.copyWith(refundSuggestion: value));
  });
}
}


/// @nodoc
mixin _$ReviewCounts {

 int get needsReview; int get couldntMatch; int get waitingForSms;
/// Create a copy of ReviewCounts
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ReviewCountsCopyWith<ReviewCounts> get copyWith => _$ReviewCountsCopyWithImpl<ReviewCounts>(this as ReviewCounts, _$identity);

  /// Serializes this ReviewCounts to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ReviewCounts;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ReviewCounts&&(identical(other.needsReview, _this.needsReview) || other.needsReview == _this.needsReview)&&(identical(other.couldntMatch, _this.couldntMatch) || other.couldntMatch == _this.couldntMatch)&&(identical(other.waitingForSms, _this.waitingForSms) || other.waitingForSms == _this.waitingForSms));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ReviewCounts;
  return Object.hash(runtimeType,_this.needsReview,_this.couldntMatch,_this.waitingForSms);
}

@override
String toString() {
  final _this = this as ReviewCounts;
  return 'ReviewCounts(needsReview: ${_this.needsReview}, couldntMatch: ${_this.couldntMatch}, waitingForSms: ${_this.waitingForSms})';
}


}

/// @nodoc
abstract mixin class $ReviewCountsCopyWith<$Res>  {
  factory $ReviewCountsCopyWith(ReviewCounts value, $Res Function(ReviewCounts) _then) = _$ReviewCountsCopyWithImpl;
@useResult
$Res call({
 int needsReview, int couldntMatch, int waitingForSms
});




}
/// @nodoc
class _$ReviewCountsCopyWithImpl<$Res>
    implements $ReviewCountsCopyWith<$Res> {
  _$ReviewCountsCopyWithImpl(this._self, this._then);

  final ReviewCounts _self;
  final $Res Function(ReviewCounts) _then;

/// Create a copy of ReviewCounts
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? needsReview = null,Object? couldntMatch = null,Object? waitingForSms = null,}) {
  return _then(ReviewCounts(
needsReview: null == needsReview ? _self.needsReview : needsReview // ignore: cast_nullable_to_non_nullable
as int,couldntMatch: null == couldntMatch ? _self.couldntMatch : couldntMatch // ignore: cast_nullable_to_non_nullable
as int,waitingForSms: null == waitingForSms ? _self.waitingForSms : waitingForSms // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ReviewCounts].
extension ReviewCountsPatterns on ReviewCounts {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ReviewCounts value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ReviewCounts() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ReviewCounts value)  $default,){
final _that = this;
switch (_that) {
case _ReviewCounts():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ReviewCounts value)?  $default,){
final _that = this;
switch (_that) {
case _ReviewCounts() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int needsReview,  int couldntMatch,  int waitingForSms)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ReviewCounts() when $default != null:
return $default(_that.needsReview,_that.couldntMatch,_that.waitingForSms);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int needsReview,  int couldntMatch,  int waitingForSms)  $default,) {final _that = this;
switch (_that) {
case _ReviewCounts():
return $default(_that.needsReview,_that.couldntMatch,_that.waitingForSms);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int needsReview,  int couldntMatch,  int waitingForSms)?  $default,) {final _that = this;
switch (_that) {
case _ReviewCounts() when $default != null:
return $default(_that.needsReview,_that.couldntMatch,_that.waitingForSms);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ReviewCounts implements ReviewCounts {
  const _ReviewCounts({this.needsReview = 0, this.couldntMatch = 0, this.waitingForSms = 0});
  factory _ReviewCounts.fromJson(Map<String, dynamic> json) => _$ReviewCountsFromJson(json);

@override@JsonKey() final  int needsReview;
@override@JsonKey() final  int couldntMatch;
@override@JsonKey() final  int waitingForSms;

/// Create a copy of ReviewCounts
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ReviewCountsCopyWith<_ReviewCounts> get copyWith => __$ReviewCountsCopyWithImpl<_ReviewCounts>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ReviewCountsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ReviewCounts&&(identical(other.needsReview, needsReview) || other.needsReview == needsReview)&&(identical(other.couldntMatch, couldntMatch) || other.couldntMatch == couldntMatch)&&(identical(other.waitingForSms, waitingForSms) || other.waitingForSms == waitingForSms));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,needsReview,couldntMatch,waitingForSms);
}

@override
String toString() {
    return 'ReviewCounts(needsReview: $needsReview, couldntMatch: $couldntMatch, waitingForSms: $waitingForSms)';
}


}

/// @nodoc
abstract mixin class _$ReviewCountsCopyWith<$Res> implements $ReviewCountsCopyWith<$Res> {
  factory _$ReviewCountsCopyWith(_ReviewCounts value, $Res Function(_ReviewCounts) _then) = __$ReviewCountsCopyWithImpl;
@override @useResult
$Res call({
 int needsReview, int couldntMatch, int waitingForSms
});




}
/// @nodoc
class __$ReviewCountsCopyWithImpl<$Res>
    implements _$ReviewCountsCopyWith<$Res> {
  __$ReviewCountsCopyWithImpl(this._self, this._then);

  final _ReviewCounts _self;
  final $Res Function(_ReviewCounts) _then;

/// Create a copy of ReviewCounts
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? needsReview = null,Object? couldntMatch = null,Object? waitingForSms = null,}) {
  return _then(_ReviewCounts(
needsReview: null == needsReview ? _self.needsReview : needsReview // ignore: cast_nullable_to_non_nullable
as int,couldntMatch: null == couldntMatch ? _self.couldntMatch : couldntMatch // ignore: cast_nullable_to_non_nullable
as int,waitingForSms: null == waitingForSms ? _self.waitingForSms : waitingForSms // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$ReviewInbox {

 ReviewCounts get counts; List<ReviewTransaction> get needsReview; List<Capture> get couldntMatch;
/// Create a copy of ReviewInbox
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ReviewInboxCopyWith<ReviewInbox> get copyWith => _$ReviewInboxCopyWithImpl<ReviewInbox>(this as ReviewInbox, _$identity);

  /// Serializes this ReviewInbox to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as ReviewInbox;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ReviewInbox&&(identical(other.counts, _this.counts) || other.counts == _this.counts)&&const DeepCollectionEquality().equals(other.needsReview, _this.needsReview)&&const DeepCollectionEquality().equals(other.couldntMatch, _this.couldntMatch));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as ReviewInbox;
  return Object.hash(runtimeType,_this.counts,const DeepCollectionEquality().hash(_this.needsReview),const DeepCollectionEquality().hash(_this.couldntMatch));
}

@override
String toString() {
  final _this = this as ReviewInbox;
  return 'ReviewInbox(counts: ${_this.counts}, needsReview: ${_this.needsReview}, couldntMatch: ${_this.couldntMatch})';
}


}

/// @nodoc
abstract mixin class $ReviewInboxCopyWith<$Res>  {
  factory $ReviewInboxCopyWith(ReviewInbox value, $Res Function(ReviewInbox) _then) = _$ReviewInboxCopyWithImpl;
@useResult
$Res call({
 ReviewCounts counts, List<ReviewTransaction> needsReview, List<Capture> couldntMatch
});


$ReviewCountsCopyWith<$Res> get counts;

}
/// @nodoc
class _$ReviewInboxCopyWithImpl<$Res>
    implements $ReviewInboxCopyWith<$Res> {
  _$ReviewInboxCopyWithImpl(this._self, this._then);

  final ReviewInbox _self;
  final $Res Function(ReviewInbox) _then;

/// Create a copy of ReviewInbox
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? counts = null,Object? needsReview = null,Object? couldntMatch = null,}) {
  return _then(ReviewInbox(
counts: null == counts ? _self.counts : counts // ignore: cast_nullable_to_non_nullable
as ReviewCounts,needsReview: null == needsReview ? _self.needsReview : needsReview // ignore: cast_nullable_to_non_nullable
as List<ReviewTransaction>,couldntMatch: null == couldntMatch ? _self.couldntMatch : couldntMatch // ignore: cast_nullable_to_non_nullable
as List<Capture>,
  ));
}
/// Create a copy of ReviewInbox
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReviewCountsCopyWith<$Res> get counts {
  
  return $ReviewCountsCopyWith<$Res>(_self.counts, (value) {
    return _then(_self.copyWith(counts: value));
  });
}
}


/// Adds pattern-matching-related methods to [ReviewInbox].
extension ReviewInboxPatterns on ReviewInbox {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ReviewInbox value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ReviewInbox() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ReviewInbox value)  $default,){
final _that = this;
switch (_that) {
case _ReviewInbox():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ReviewInbox value)?  $default,){
final _that = this;
switch (_that) {
case _ReviewInbox() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ReviewCounts counts,  List<ReviewTransaction> needsReview,  List<Capture> couldntMatch)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ReviewInbox() when $default != null:
return $default(_that.counts,_that.needsReview,_that.couldntMatch);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ReviewCounts counts,  List<ReviewTransaction> needsReview,  List<Capture> couldntMatch)  $default,) {final _that = this;
switch (_that) {
case _ReviewInbox():
return $default(_that.counts,_that.needsReview,_that.couldntMatch);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ReviewCounts counts,  List<ReviewTransaction> needsReview,  List<Capture> couldntMatch)?  $default,) {final _that = this;
switch (_that) {
case _ReviewInbox() when $default != null:
return $default(_that.counts,_that.needsReview,_that.couldntMatch);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ReviewInbox implements ReviewInbox {
  const _ReviewInbox({this.counts = const ReviewCounts(),  List<ReviewTransaction> needsReview = const <ReviewTransaction>[],  List<Capture> couldntMatch = const <Capture>[]}): _needsReview = needsReview,_couldntMatch = couldntMatch;
  factory _ReviewInbox.fromJson(Map<String, dynamic> json) => _$ReviewInboxFromJson(json);

@override@JsonKey() final  ReviewCounts counts;
 final  List<ReviewTransaction> _needsReview;
@override@JsonKey() List<ReviewTransaction> get needsReview {
  if (_needsReview is EqualUnmodifiableListView) return _needsReview;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_needsReview);
}

 final  List<Capture> _couldntMatch;
@override@JsonKey() List<Capture> get couldntMatch {
  if (_couldntMatch is EqualUnmodifiableListView) return _couldntMatch;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_couldntMatch);
}


/// Create a copy of ReviewInbox
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ReviewInboxCopyWith<_ReviewInbox> get copyWith => __$ReviewInboxCopyWithImpl<_ReviewInbox>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ReviewInboxToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _ReviewInbox&&(identical(other.counts, counts) || other.counts == counts)&&const DeepCollectionEquality().equals(other.needsReview, _needsReview)&&const DeepCollectionEquality().equals(other.couldntMatch, _couldntMatch));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,counts,const DeepCollectionEquality().hash(_needsReview),const DeepCollectionEquality().hash(_couldntMatch));
}

@override
String toString() {
    return 'ReviewInbox(counts: $counts, needsReview: $needsReview, couldntMatch: $couldntMatch)';
}


}

/// @nodoc
abstract mixin class _$ReviewInboxCopyWith<$Res> implements $ReviewInboxCopyWith<$Res> {
  factory _$ReviewInboxCopyWith(_ReviewInbox value, $Res Function(_ReviewInbox) _then) = __$ReviewInboxCopyWithImpl;
@override @useResult
$Res call({
 ReviewCounts counts, List<ReviewTransaction> needsReview, List<Capture> couldntMatch
});


@override $ReviewCountsCopyWith<$Res> get counts;

}
/// @nodoc
class __$ReviewInboxCopyWithImpl<$Res>
    implements _$ReviewInboxCopyWith<$Res> {
  __$ReviewInboxCopyWithImpl(this._self, this._then);

  final _ReviewInbox _self;
  final $Res Function(_ReviewInbox) _then;

/// Create a copy of ReviewInbox
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? counts = null,Object? needsReview = null,Object? couldntMatch = null,}) {
  return _then(_ReviewInbox(
counts: null == counts ? _self.counts : counts // ignore: cast_nullable_to_non_nullable
as ReviewCounts,needsReview: null == needsReview ? _self._needsReview : needsReview // ignore: cast_nullable_to_non_nullable
as List<ReviewTransaction>,couldntMatch: null == couldntMatch ? _self._couldntMatch : couldntMatch // ignore: cast_nullable_to_non_nullable
as List<Capture>,
  ));
}

/// Create a copy of ReviewInbox
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReviewCountsCopyWith<$Res> get counts {
  
  return $ReviewCountsCopyWith<$Res>(_self.counts, (value) {
    return _then(_self.copyWith(counts: value));
  });
}
}


/// @nodoc
mixin _$CorrectionSnapshot {

 int? get amount; String? get type; String? get accountId; String? get accountName; String? get category; String? get date; String? get description;
/// Create a copy of CorrectionSnapshot
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CorrectionSnapshotCopyWith<CorrectionSnapshot> get copyWith => _$CorrectionSnapshotCopyWithImpl<CorrectionSnapshot>(this as CorrectionSnapshot, _$identity);

  /// Serializes this CorrectionSnapshot to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CorrectionSnapshot;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CorrectionSnapshot&&(identical(other.amount, _this.amount) || other.amount == _this.amount)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.accountId, _this.accountId) || other.accountId == _this.accountId)&&(identical(other.accountName, _this.accountName) || other.accountName == _this.accountName)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.date, _this.date) || other.date == _this.date)&&(identical(other.description, _this.description) || other.description == _this.description));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CorrectionSnapshot;
  return Object.hash(runtimeType,_this.amount,_this.type,_this.accountId,_this.accountName,_this.category,_this.date,_this.description);
}

@override
String toString() {
  final _this = this as CorrectionSnapshot;
  return 'CorrectionSnapshot(amount: ${_this.amount}, type: ${_this.type}, accountId: ${_this.accountId}, accountName: ${_this.accountName}, category: ${_this.category}, date: ${_this.date}, description: ${_this.description})';
}


}

/// @nodoc
abstract mixin class $CorrectionSnapshotCopyWith<$Res>  {
  factory $CorrectionSnapshotCopyWith(CorrectionSnapshot value, $Res Function(CorrectionSnapshot) _then) = _$CorrectionSnapshotCopyWithImpl;
@useResult
$Res call({
 int? amount, String? type, String? accountId, String? accountName, String? category, String? date, String? description
});




}
/// @nodoc
class _$CorrectionSnapshotCopyWithImpl<$Res>
    implements $CorrectionSnapshotCopyWith<$Res> {
  _$CorrectionSnapshotCopyWithImpl(this._self, this._then);

  final CorrectionSnapshot _self;
  final $Res Function(CorrectionSnapshot) _then;

/// Create a copy of CorrectionSnapshot
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? amount = freezed,Object? type = freezed,Object? accountId = freezed,Object? accountName = freezed,Object? category = freezed,Object? date = freezed,Object? description = freezed,}) {
  return _then(CorrectionSnapshot(
amount: freezed == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int?,type: freezed == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String?,accountId: freezed == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String?,accountName: freezed == accountName ? _self.accountName : accountName // ignore: cast_nullable_to_non_nullable
as String?,category: freezed == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String?,date: freezed == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as String?,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [CorrectionSnapshot].
extension CorrectionSnapshotPatterns on CorrectionSnapshot {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CorrectionSnapshot value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CorrectionSnapshot() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CorrectionSnapshot value)  $default,){
final _that = this;
switch (_that) {
case _CorrectionSnapshot():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CorrectionSnapshot value)?  $default,){
final _that = this;
switch (_that) {
case _CorrectionSnapshot() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int? amount,  String? type,  String? accountId,  String? accountName,  String? category,  String? date,  String? description)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CorrectionSnapshot() when $default != null:
return $default(_that.amount,_that.type,_that.accountId,_that.accountName,_that.category,_that.date,_that.description);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int? amount,  String? type,  String? accountId,  String? accountName,  String? category,  String? date,  String? description)  $default,) {final _that = this;
switch (_that) {
case _CorrectionSnapshot():
return $default(_that.amount,_that.type,_that.accountId,_that.accountName,_that.category,_that.date,_that.description);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int? amount,  String? type,  String? accountId,  String? accountName,  String? category,  String? date,  String? description)?  $default,) {final _that = this;
switch (_that) {
case _CorrectionSnapshot() when $default != null:
return $default(_that.amount,_that.type,_that.accountId,_that.accountName,_that.category,_that.date,_that.description);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CorrectionSnapshot implements CorrectionSnapshot {
  const _CorrectionSnapshot({this.amount, this.type, this.accountId, this.accountName, this.category, this.date, this.description});
  factory _CorrectionSnapshot.fromJson(Map<String, dynamic> json) => _$CorrectionSnapshotFromJson(json);

@override final  int? amount;
@override final  String? type;
@override final  String? accountId;
@override final  String? accountName;
@override final  String? category;
@override final  String? date;
@override final  String? description;

/// Create a copy of CorrectionSnapshot
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CorrectionSnapshotCopyWith<_CorrectionSnapshot> get copyWith => __$CorrectionSnapshotCopyWithImpl<_CorrectionSnapshot>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CorrectionSnapshotToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CorrectionSnapshot&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.type, type) || other.type == type)&&(identical(other.accountId, accountId) || other.accountId == accountId)&&(identical(other.accountName, accountName) || other.accountName == accountName)&&(identical(other.category, category) || other.category == category)&&(identical(other.date, date) || other.date == date)&&(identical(other.description, description) || other.description == description));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,amount,type,accountId,accountName,category,date,description);
}

@override
String toString() {
    return 'CorrectionSnapshot(amount: $amount, type: $type, accountId: $accountId, accountName: $accountName, category: $category, date: $date, description: $description)';
}


}

/// @nodoc
abstract mixin class _$CorrectionSnapshotCopyWith<$Res> implements $CorrectionSnapshotCopyWith<$Res> {
  factory _$CorrectionSnapshotCopyWith(_CorrectionSnapshot value, $Res Function(_CorrectionSnapshot) _then) = __$CorrectionSnapshotCopyWithImpl;
@override @useResult
$Res call({
 int? amount, String? type, String? accountId, String? accountName, String? category, String? date, String? description
});




}
/// @nodoc
class __$CorrectionSnapshotCopyWithImpl<$Res>
    implements _$CorrectionSnapshotCopyWith<$Res> {
  __$CorrectionSnapshotCopyWithImpl(this._self, this._then);

  final _CorrectionSnapshot _self;
  final $Res Function(_CorrectionSnapshot) _then;

/// Create a copy of CorrectionSnapshot
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? amount = freezed,Object? type = freezed,Object? accountId = freezed,Object? accountName = freezed,Object? category = freezed,Object? date = freezed,Object? description = freezed,}) {
  return _then(_CorrectionSnapshot(
amount: freezed == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int?,type: freezed == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String?,accountId: freezed == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String?,accountName: freezed == accountName ? _self.accountName : accountName // ignore: cast_nullable_to_non_nullable
as String?,category: freezed == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String?,date: freezed == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as String?,description: freezed == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$BalanceEffect {

 String get accountId; int get delta;
/// Create a copy of BalanceEffect
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BalanceEffectCopyWith<BalanceEffect> get copyWith => _$BalanceEffectCopyWithImpl<BalanceEffect>(this as BalanceEffect, _$identity);

  /// Serializes this BalanceEffect to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as BalanceEffect;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is BalanceEffect&&(identical(other.accountId, _this.accountId) || other.accountId == _this.accountId)&&(identical(other.delta, _this.delta) || other.delta == _this.delta));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as BalanceEffect;
  return Object.hash(runtimeType,_this.accountId,_this.delta);
}

@override
String toString() {
  final _this = this as BalanceEffect;
  return 'BalanceEffect(accountId: ${_this.accountId}, delta: ${_this.delta})';
}


}

/// @nodoc
abstract mixin class $BalanceEffectCopyWith<$Res>  {
  factory $BalanceEffectCopyWith(BalanceEffect value, $Res Function(BalanceEffect) _then) = _$BalanceEffectCopyWithImpl;
@useResult
$Res call({
 String accountId, int delta
});




}
/// @nodoc
class _$BalanceEffectCopyWithImpl<$Res>
    implements $BalanceEffectCopyWith<$Res> {
  _$BalanceEffectCopyWithImpl(this._self, this._then);

  final BalanceEffect _self;
  final $Res Function(BalanceEffect) _then;

/// Create a copy of BalanceEffect
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? accountId = null,Object? delta = null,}) {
  return _then(BalanceEffect(
accountId: null == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String,delta: null == delta ? _self.delta : delta // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [BalanceEffect].
extension BalanceEffectPatterns on BalanceEffect {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _BalanceEffect value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _BalanceEffect() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _BalanceEffect value)  $default,){
final _that = this;
switch (_that) {
case _BalanceEffect():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _BalanceEffect value)?  $default,){
final _that = this;
switch (_that) {
case _BalanceEffect() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String accountId,  int delta)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _BalanceEffect() when $default != null:
return $default(_that.accountId,_that.delta);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String accountId,  int delta)  $default,) {final _that = this;
switch (_that) {
case _BalanceEffect():
return $default(_that.accountId,_that.delta);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String accountId,  int delta)?  $default,) {final _that = this;
switch (_that) {
case _BalanceEffect() when $default != null:
return $default(_that.accountId,_that.delta);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _BalanceEffect implements BalanceEffect {
  const _BalanceEffect({required this.accountId, required this.delta});
  factory _BalanceEffect.fromJson(Map<String, dynamic> json) => _$BalanceEffectFromJson(json);

@override final  String accountId;
@override final  int delta;

/// Create a copy of BalanceEffect
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$BalanceEffectCopyWith<_BalanceEffect> get copyWith => __$BalanceEffectCopyWithImpl<_BalanceEffect>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$BalanceEffectToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _BalanceEffect&&(identical(other.accountId, accountId) || other.accountId == accountId)&&(identical(other.delta, delta) || other.delta == delta));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,accountId,delta);
}

@override
String toString() {
    return 'BalanceEffect(accountId: $accountId, delta: $delta)';
}


}

/// @nodoc
abstract mixin class _$BalanceEffectCopyWith<$Res> implements $BalanceEffectCopyWith<$Res> {
  factory _$BalanceEffectCopyWith(_BalanceEffect value, $Res Function(_BalanceEffect) _then) = __$BalanceEffectCopyWithImpl;
@override @useResult
$Res call({
 String accountId, int delta
});




}
/// @nodoc
class __$BalanceEffectCopyWithImpl<$Res>
    implements _$BalanceEffectCopyWith<$Res> {
  __$BalanceEffectCopyWithImpl(this._self, this._then);

  final _BalanceEffect _self;
  final $Res Function(_BalanceEffect) _then;

/// Create a copy of BalanceEffect
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? accountId = null,Object? delta = null,}) {
  return _then(_BalanceEffect(
accountId: null == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String,delta: null == delta ? _self.delta : delta // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$Correction {

 String get id; String get transactionId; String? get capturedMessageId; CorrectionSnapshot? get before; CorrectionSnapshot? get after; List<String> get changedFields; String get reason; String? get note; String get via; List<BalanceEffect> get balanceEffects; DateTime get createdAt; String? get transactionLabel;
/// Create a copy of Correction
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CorrectionCopyWith<Correction> get copyWith => _$CorrectionCopyWithImpl<Correction>(this as Correction, _$identity);

  /// Serializes this Correction to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Correction;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Correction&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.transactionId, _this.transactionId) || other.transactionId == _this.transactionId)&&(identical(other.capturedMessageId, _this.capturedMessageId) || other.capturedMessageId == _this.capturedMessageId)&&(identical(other.before, _this.before) || other.before == _this.before)&&(identical(other.after, _this.after) || other.after == _this.after)&&const DeepCollectionEquality().equals(other.changedFields, _this.changedFields)&&(identical(other.reason, _this.reason) || other.reason == _this.reason)&&(identical(other.note, _this.note) || other.note == _this.note)&&(identical(other.via, _this.via) || other.via == _this.via)&&const DeepCollectionEquality().equals(other.balanceEffects, _this.balanceEffects)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.transactionLabel, _this.transactionLabel) || other.transactionLabel == _this.transactionLabel));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Correction;
  return Object.hash(runtimeType,_this.id,_this.transactionId,_this.capturedMessageId,_this.before,_this.after,const DeepCollectionEquality().hash(_this.changedFields),_this.reason,_this.note,_this.via,const DeepCollectionEquality().hash(_this.balanceEffects),_this.createdAt,_this.transactionLabel);
}

@override
String toString() {
  final _this = this as Correction;
  return 'Correction(id: ${_this.id}, transactionId: ${_this.transactionId}, capturedMessageId: ${_this.capturedMessageId}, before: ${_this.before}, after: ${_this.after}, changedFields: ${_this.changedFields}, reason: ${_this.reason}, note: ${_this.note}, via: ${_this.via}, balanceEffects: ${_this.balanceEffects}, createdAt: ${_this.createdAt}, transactionLabel: ${_this.transactionLabel})';
}


}

/// @nodoc
abstract mixin class $CorrectionCopyWith<$Res>  {
  factory $CorrectionCopyWith(Correction value, $Res Function(Correction) _then) = _$CorrectionCopyWithImpl;
@useResult
$Res call({
 String id, String transactionId, String? capturedMessageId, CorrectionSnapshot? before, CorrectionSnapshot? after, List<String> changedFields, String reason, String? note, String via, List<BalanceEffect> balanceEffects, DateTime createdAt, String? transactionLabel
});


$CorrectionSnapshotCopyWith<$Res>? get before;$CorrectionSnapshotCopyWith<$Res>? get after;

}
/// @nodoc
class _$CorrectionCopyWithImpl<$Res>
    implements $CorrectionCopyWith<$Res> {
  _$CorrectionCopyWithImpl(this._self, this._then);

  final Correction _self;
  final $Res Function(Correction) _then;

/// Create a copy of Correction
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? transactionId = null,Object? capturedMessageId = freezed,Object? before = freezed,Object? after = freezed,Object? changedFields = null,Object? reason = null,Object? note = freezed,Object? via = null,Object? balanceEffects = null,Object? createdAt = null,Object? transactionLabel = freezed,}) {
  return _then(Correction(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,transactionId: null == transactionId ? _self.transactionId : transactionId // ignore: cast_nullable_to_non_nullable
as String,capturedMessageId: freezed == capturedMessageId ? _self.capturedMessageId : capturedMessageId // ignore: cast_nullable_to_non_nullable
as String?,before: freezed == before ? _self.before : before // ignore: cast_nullable_to_non_nullable
as CorrectionSnapshot?,after: freezed == after ? _self.after : after // ignore: cast_nullable_to_non_nullable
as CorrectionSnapshot?,changedFields: null == changedFields ? _self.changedFields : changedFields // ignore: cast_nullable_to_non_nullable
as List<String>,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,via: null == via ? _self.via : via // ignore: cast_nullable_to_non_nullable
as String,balanceEffects: null == balanceEffects ? _self.balanceEffects : balanceEffects // ignore: cast_nullable_to_non_nullable
as List<BalanceEffect>,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,transactionLabel: freezed == transactionLabel ? _self.transactionLabel : transactionLabel // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}
/// Create a copy of Correction
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CorrectionSnapshotCopyWith<$Res>? get before {
    if (_self.before == null) {
    return null;
  }

  return $CorrectionSnapshotCopyWith<$Res>(_self.before!, (value) {
    return _then(_self.copyWith(before: value));
  });
}/// Create a copy of Correction
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CorrectionSnapshotCopyWith<$Res>? get after {
    if (_self.after == null) {
    return null;
  }

  return $CorrectionSnapshotCopyWith<$Res>(_self.after!, (value) {
    return _then(_self.copyWith(after: value));
  });
}
}


/// Adds pattern-matching-related methods to [Correction].
extension CorrectionPatterns on Correction {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Correction value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Correction() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Correction value)  $default,){
final _that = this;
switch (_that) {
case _Correction():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Correction value)?  $default,){
final _that = this;
switch (_that) {
case _Correction() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String transactionId,  String? capturedMessageId,  CorrectionSnapshot? before,  CorrectionSnapshot? after,  List<String> changedFields,  String reason,  String? note,  String via,  List<BalanceEffect> balanceEffects,  DateTime createdAt,  String? transactionLabel)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Correction() when $default != null:
return $default(_that.id,_that.transactionId,_that.capturedMessageId,_that.before,_that.after,_that.changedFields,_that.reason,_that.note,_that.via,_that.balanceEffects,_that.createdAt,_that.transactionLabel);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String transactionId,  String? capturedMessageId,  CorrectionSnapshot? before,  CorrectionSnapshot? after,  List<String> changedFields,  String reason,  String? note,  String via,  List<BalanceEffect> balanceEffects,  DateTime createdAt,  String? transactionLabel)  $default,) {final _that = this;
switch (_that) {
case _Correction():
return $default(_that.id,_that.transactionId,_that.capturedMessageId,_that.before,_that.after,_that.changedFields,_that.reason,_that.note,_that.via,_that.balanceEffects,_that.createdAt,_that.transactionLabel);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String transactionId,  String? capturedMessageId,  CorrectionSnapshot? before,  CorrectionSnapshot? after,  List<String> changedFields,  String reason,  String? note,  String via,  List<BalanceEffect> balanceEffects,  DateTime createdAt,  String? transactionLabel)?  $default,) {final _that = this;
switch (_that) {
case _Correction() when $default != null:
return $default(_that.id,_that.transactionId,_that.capturedMessageId,_that.before,_that.after,_that.changedFields,_that.reason,_that.note,_that.via,_that.balanceEffects,_that.createdAt,_that.transactionLabel);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Correction implements Correction {
  const _Correction({required this.id, required this.transactionId, this.capturedMessageId, this.before, this.after,  List<String> changedFields = const <String>[], required this.reason, this.note, required this.via,  List<BalanceEffect> balanceEffects = const <BalanceEffect>[], required this.createdAt, this.transactionLabel}): _changedFields = changedFields,_balanceEffects = balanceEffects;
  factory _Correction.fromJson(Map<String, dynamic> json) => _$CorrectionFromJson(json);

@override final  String id;
@override final  String transactionId;
@override final  String? capturedMessageId;
@override final  CorrectionSnapshot? before;
@override final  CorrectionSnapshot? after;
 final  List<String> _changedFields;
@override@JsonKey() List<String> get changedFields {
  if (_changedFields is EqualUnmodifiableListView) return _changedFields;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_changedFields);
}

@override final  String reason;
@override final  String? note;
@override final  String via;
 final  List<BalanceEffect> _balanceEffects;
@override@JsonKey() List<BalanceEffect> get balanceEffects {
  if (_balanceEffects is EqualUnmodifiableListView) return _balanceEffects;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_balanceEffects);
}

@override final  DateTime createdAt;
@override final  String? transactionLabel;

/// Create a copy of Correction
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CorrectionCopyWith<_Correction> get copyWith => __$CorrectionCopyWithImpl<_Correction>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CorrectionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Correction&&(identical(other.id, id) || other.id == id)&&(identical(other.transactionId, transactionId) || other.transactionId == transactionId)&&(identical(other.capturedMessageId, capturedMessageId) || other.capturedMessageId == capturedMessageId)&&(identical(other.before, before) || other.before == before)&&(identical(other.after, after) || other.after == after)&&const DeepCollectionEquality().equals(other.changedFields, _changedFields)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.note, note) || other.note == note)&&(identical(other.via, via) || other.via == via)&&const DeepCollectionEquality().equals(other.balanceEffects, _balanceEffects)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.transactionLabel, transactionLabel) || other.transactionLabel == transactionLabel));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,transactionId,capturedMessageId,before,after,const DeepCollectionEquality().hash(_changedFields),reason,note,via,const DeepCollectionEquality().hash(_balanceEffects),createdAt,transactionLabel);
}

@override
String toString() {
    return 'Correction(id: $id, transactionId: $transactionId, capturedMessageId: $capturedMessageId, before: $before, after: $after, changedFields: $changedFields, reason: $reason, note: $note, via: $via, balanceEffects: $balanceEffects, createdAt: $createdAt, transactionLabel: $transactionLabel)';
}


}

/// @nodoc
abstract mixin class _$CorrectionCopyWith<$Res> implements $CorrectionCopyWith<$Res> {
  factory _$CorrectionCopyWith(_Correction value, $Res Function(_Correction) _then) = __$CorrectionCopyWithImpl;
@override @useResult
$Res call({
 String id, String transactionId, String? capturedMessageId, CorrectionSnapshot? before, CorrectionSnapshot? after, List<String> changedFields, String reason, String? note, String via, List<BalanceEffect> balanceEffects, DateTime createdAt, String? transactionLabel
});


@override $CorrectionSnapshotCopyWith<$Res>? get before;@override $CorrectionSnapshotCopyWith<$Res>? get after;

}
/// @nodoc
class __$CorrectionCopyWithImpl<$Res>
    implements _$CorrectionCopyWith<$Res> {
  __$CorrectionCopyWithImpl(this._self, this._then);

  final _Correction _self;
  final $Res Function(_Correction) _then;

/// Create a copy of Correction
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? transactionId = null,Object? capturedMessageId = freezed,Object? before = freezed,Object? after = freezed,Object? changedFields = null,Object? reason = null,Object? note = freezed,Object? via = null,Object? balanceEffects = null,Object? createdAt = null,Object? transactionLabel = freezed,}) {
  return _then(_Correction(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,transactionId: null == transactionId ? _self.transactionId : transactionId // ignore: cast_nullable_to_non_nullable
as String,capturedMessageId: freezed == capturedMessageId ? _self.capturedMessageId : capturedMessageId // ignore: cast_nullable_to_non_nullable
as String?,before: freezed == before ? _self.before : before // ignore: cast_nullable_to_non_nullable
as CorrectionSnapshot?,after: freezed == after ? _self.after : after // ignore: cast_nullable_to_non_nullable
as CorrectionSnapshot?,changedFields: null == changedFields ? _self._changedFields : changedFields // ignore: cast_nullable_to_non_nullable
as List<String>,reason: null == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,via: null == via ? _self.via : via // ignore: cast_nullable_to_non_nullable
as String,balanceEffects: null == balanceEffects ? _self._balanceEffects : balanceEffects // ignore: cast_nullable_to_non_nullable
as List<BalanceEffect>,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,transactionLabel: freezed == transactionLabel ? _self.transactionLabel : transactionLabel // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

/// Create a copy of Correction
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CorrectionSnapshotCopyWith<$Res>? get before {
    if (_self.before == null) {
    return null;
  }

  return $CorrectionSnapshotCopyWith<$Res>(_self.before!, (value) {
    return _then(_self.copyWith(before: value));
  });
}/// Create a copy of Correction
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CorrectionSnapshotCopyWith<$Res>? get after {
    if (_self.after == null) {
    return null;
  }

  return $CorrectionSnapshotCopyWith<$Res>(_self.after!, (value) {
    return _then(_self.copyWith(after: value));
  });
}
}


/// @nodoc
mixin _$Provenance {

 ReviewTransaction get transaction; String? get sourceCaptureId; List<Capture> get captures; List<Correction> get corrections;
/// Create a copy of Provenance
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ProvenanceCopyWith<Provenance> get copyWith => _$ProvenanceCopyWithImpl<Provenance>(this as Provenance, _$identity);

  /// Serializes this Provenance to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Provenance;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Provenance&&(identical(other.transaction, _this.transaction) || other.transaction == _this.transaction)&&(identical(other.sourceCaptureId, _this.sourceCaptureId) || other.sourceCaptureId == _this.sourceCaptureId)&&const DeepCollectionEquality().equals(other.captures, _this.captures)&&const DeepCollectionEquality().equals(other.corrections, _this.corrections));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Provenance;
  return Object.hash(runtimeType,_this.transaction,_this.sourceCaptureId,const DeepCollectionEquality().hash(_this.captures),const DeepCollectionEquality().hash(_this.corrections));
}

@override
String toString() {
  final _this = this as Provenance;
  return 'Provenance(transaction: ${_this.transaction}, sourceCaptureId: ${_this.sourceCaptureId}, captures: ${_this.captures}, corrections: ${_this.corrections})';
}


}

/// @nodoc
abstract mixin class $ProvenanceCopyWith<$Res>  {
  factory $ProvenanceCopyWith(Provenance value, $Res Function(Provenance) _then) = _$ProvenanceCopyWithImpl;
@useResult
$Res call({
 ReviewTransaction transaction, String? sourceCaptureId, List<Capture> captures, List<Correction> corrections
});


$ReviewTransactionCopyWith<$Res> get transaction;

}
/// @nodoc
class _$ProvenanceCopyWithImpl<$Res>
    implements $ProvenanceCopyWith<$Res> {
  _$ProvenanceCopyWithImpl(this._self, this._then);

  final Provenance _self;
  final $Res Function(Provenance) _then;

/// Create a copy of Provenance
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? transaction = null,Object? sourceCaptureId = freezed,Object? captures = null,Object? corrections = null,}) {
  return _then(Provenance(
transaction: null == transaction ? _self.transaction : transaction // ignore: cast_nullable_to_non_nullable
as ReviewTransaction,sourceCaptureId: freezed == sourceCaptureId ? _self.sourceCaptureId : sourceCaptureId // ignore: cast_nullable_to_non_nullable
as String?,captures: null == captures ? _self.captures : captures // ignore: cast_nullable_to_non_nullable
as List<Capture>,corrections: null == corrections ? _self.corrections : corrections // ignore: cast_nullable_to_non_nullable
as List<Correction>,
  ));
}
/// Create a copy of Provenance
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReviewTransactionCopyWith<$Res> get transaction {
  
  return $ReviewTransactionCopyWith<$Res>(_self.transaction, (value) {
    return _then(_self.copyWith(transaction: value));
  });
}
}


/// Adds pattern-matching-related methods to [Provenance].
extension ProvenancePatterns on Provenance {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Provenance value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Provenance() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Provenance value)  $default,){
final _that = this;
switch (_that) {
case _Provenance():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Provenance value)?  $default,){
final _that = this;
switch (_that) {
case _Provenance() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( ReviewTransaction transaction,  String? sourceCaptureId,  List<Capture> captures,  List<Correction> corrections)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Provenance() when $default != null:
return $default(_that.transaction,_that.sourceCaptureId,_that.captures,_that.corrections);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( ReviewTransaction transaction,  String? sourceCaptureId,  List<Capture> captures,  List<Correction> corrections)  $default,) {final _that = this;
switch (_that) {
case _Provenance():
return $default(_that.transaction,_that.sourceCaptureId,_that.captures,_that.corrections);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( ReviewTransaction transaction,  String? sourceCaptureId,  List<Capture> captures,  List<Correction> corrections)?  $default,) {final _that = this;
switch (_that) {
case _Provenance() when $default != null:
return $default(_that.transaction,_that.sourceCaptureId,_that.captures,_that.corrections);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Provenance implements Provenance {
  const _Provenance({required this.transaction, this.sourceCaptureId,  List<Capture> captures = const <Capture>[],  List<Correction> corrections = const <Correction>[]}): _captures = captures,_corrections = corrections;
  factory _Provenance.fromJson(Map<String, dynamic> json) => _$ProvenanceFromJson(json);

@override final  ReviewTransaction transaction;
@override final  String? sourceCaptureId;
 final  List<Capture> _captures;
@override@JsonKey() List<Capture> get captures {
  if (_captures is EqualUnmodifiableListView) return _captures;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_captures);
}

 final  List<Correction> _corrections;
@override@JsonKey() List<Correction> get corrections {
  if (_corrections is EqualUnmodifiableListView) return _corrections;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_corrections);
}


/// Create a copy of Provenance
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ProvenanceCopyWith<_Provenance> get copyWith => __$ProvenanceCopyWithImpl<_Provenance>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ProvenanceToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Provenance&&(identical(other.transaction, transaction) || other.transaction == transaction)&&(identical(other.sourceCaptureId, sourceCaptureId) || other.sourceCaptureId == sourceCaptureId)&&const DeepCollectionEquality().equals(other.captures, _captures)&&const DeepCollectionEquality().equals(other.corrections, _corrections));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,transaction,sourceCaptureId,const DeepCollectionEquality().hash(_captures),const DeepCollectionEquality().hash(_corrections));
}

@override
String toString() {
    return 'Provenance(transaction: $transaction, sourceCaptureId: $sourceCaptureId, captures: $captures, corrections: $corrections)';
}


}

/// @nodoc
abstract mixin class _$ProvenanceCopyWith<$Res> implements $ProvenanceCopyWith<$Res> {
  factory _$ProvenanceCopyWith(_Provenance value, $Res Function(_Provenance) _then) = __$ProvenanceCopyWithImpl;
@override @useResult
$Res call({
 ReviewTransaction transaction, String? sourceCaptureId, List<Capture> captures, List<Correction> corrections
});


@override $ReviewTransactionCopyWith<$Res> get transaction;

}
/// @nodoc
class __$ProvenanceCopyWithImpl<$Res>
    implements _$ProvenanceCopyWith<$Res> {
  __$ProvenanceCopyWithImpl(this._self, this._then);

  final _Provenance _self;
  final $Res Function(_Provenance) _then;

/// Create a copy of Provenance
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? transaction = null,Object? sourceCaptureId = freezed,Object? captures = null,Object? corrections = null,}) {
  return _then(_Provenance(
transaction: null == transaction ? _self.transaction : transaction // ignore: cast_nullable_to_non_nullable
as ReviewTransaction,sourceCaptureId: freezed == sourceCaptureId ? _self.sourceCaptureId : sourceCaptureId // ignore: cast_nullable_to_non_nullable
as String?,captures: null == captures ? _self._captures : captures // ignore: cast_nullable_to_non_nullable
as List<Capture>,corrections: null == corrections ? _self._corrections : corrections // ignore: cast_nullable_to_non_nullable
as List<Correction>,
  ));
}

/// Create a copy of Provenance
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$ReviewTransactionCopyWith<$Res> get transaction {
  
  return $ReviewTransactionCopyWith<$Res>(_self.transaction, (value) {
    return _then(_self.copyWith(transaction: value));
  });
}
}


/// @nodoc
mixin _$Account {

@JsonKey(name: '_id') String get id; String get name; String get type; int get balance; String get currency; CreditMeta? get creditMeta; List<String> get smsLastFour;
/// Create a copy of Account
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AccountCopyWith<Account> get copyWith => _$AccountCopyWithImpl<Account>(this as Account, _$identity);

  /// Serializes this Account to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Account;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Account&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.balance, _this.balance) || other.balance == _this.balance)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.creditMeta, _this.creditMeta) || other.creditMeta == _this.creditMeta)&&const DeepCollectionEquality().equals(other.smsLastFour, _this.smsLastFour));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Account;
  return Object.hash(runtimeType,_this.id,_this.name,_this.type,_this.balance,_this.currency,_this.creditMeta,const DeepCollectionEquality().hash(_this.smsLastFour));
}

@override
String toString() {
  final _this = this as Account;
  return 'Account(id: ${_this.id}, name: ${_this.name}, type: ${_this.type}, balance: ${_this.balance}, currency: ${_this.currency}, creditMeta: ${_this.creditMeta}, smsLastFour: ${_this.smsLastFour})';
}


}

/// @nodoc
abstract mixin class $AccountCopyWith<$Res>  {
  factory $AccountCopyWith(Account value, $Res Function(Account) _then) = _$AccountCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '_id') String id, String name, String type, int balance, String currency, CreditMeta? creditMeta, List<String> smsLastFour
});


$CreditMetaCopyWith<$Res>? get creditMeta;

}
/// @nodoc
class _$AccountCopyWithImpl<$Res>
    implements $AccountCopyWith<$Res> {
  _$AccountCopyWithImpl(this._self, this._then);

  final Account _self;
  final $Res Function(Account) _then;

/// Create a copy of Account
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? type = null,Object? balance = null,Object? currency = null,Object? creditMeta = freezed,Object? smsLastFour = null,}) {
  return _then(Account(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,balance: null == balance ? _self.balance : balance // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,creditMeta: freezed == creditMeta ? _self.creditMeta : creditMeta // ignore: cast_nullable_to_non_nullable
as CreditMeta?,smsLastFour: null == smsLastFour ? _self.smsLastFour : smsLastFour // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}
/// Create a copy of Account
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CreditMetaCopyWith<$Res>? get creditMeta {
    if (_self.creditMeta == null) {
    return null;
  }

  return $CreditMetaCopyWith<$Res>(_self.creditMeta!, (value) {
    return _then(_self.copyWith(creditMeta: value));
  });
}
}


/// Adds pattern-matching-related methods to [Account].
extension AccountPatterns on Account {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Account value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Account() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Account value)  $default,){
final _that = this;
switch (_that) {
case _Account():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Account value)?  $default,){
final _that = this;
switch (_that) {
case _Account() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String name,  String type,  int balance,  String currency,  CreditMeta? creditMeta,  List<String> smsLastFour)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Account() when $default != null:
return $default(_that.id,_that.name,_that.type,_that.balance,_that.currency,_that.creditMeta,_that.smsLastFour);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String name,  String type,  int balance,  String currency,  CreditMeta? creditMeta,  List<String> smsLastFour)  $default,) {final _that = this;
switch (_that) {
case _Account():
return $default(_that.id,_that.name,_that.type,_that.balance,_that.currency,_that.creditMeta,_that.smsLastFour);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '_id')  String id,  String name,  String type,  int balance,  String currency,  CreditMeta? creditMeta,  List<String> smsLastFour)?  $default,) {final _that = this;
switch (_that) {
case _Account() when $default != null:
return $default(_that.id,_that.name,_that.type,_that.balance,_that.currency,_that.creditMeta,_that.smsLastFour);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Account implements Account {
  const _Account({@JsonKey(name: '_id') required this.id, required this.name, required this.type, this.balance = 0, this.currency = 'INR', this.creditMeta,  List<String> smsLastFour = const <String>[]}): _smsLastFour = smsLastFour;
  factory _Account.fromJson(Map<String, dynamic> json) => _$AccountFromJson(json);

@override@JsonKey(name: '_id') final  String id;
@override final  String name;
@override final  String type;
@override@JsonKey() final  int balance;
@override@JsonKey() final  String currency;
@override final  CreditMeta? creditMeta;
 final  List<String> _smsLastFour;
@override@JsonKey() List<String> get smsLastFour {
  if (_smsLastFour is EqualUnmodifiableListView) return _smsLastFour;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_smsLastFour);
}


/// Create a copy of Account
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AccountCopyWith<_Account> get copyWith => __$AccountCopyWithImpl<_Account>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AccountToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Account&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.type, type) || other.type == type)&&(identical(other.balance, balance) || other.balance == balance)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.creditMeta, creditMeta) || other.creditMeta == creditMeta)&&const DeepCollectionEquality().equals(other.smsLastFour, _smsLastFour));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,type,balance,currency,creditMeta,const DeepCollectionEquality().hash(_smsLastFour));
}

@override
String toString() {
    return 'Account(id: $id, name: $name, type: $type, balance: $balance, currency: $currency, creditMeta: $creditMeta, smsLastFour: $smsLastFour)';
}


}

/// @nodoc
abstract mixin class _$AccountCopyWith<$Res> implements $AccountCopyWith<$Res> {
  factory _$AccountCopyWith(_Account value, $Res Function(_Account) _then) = __$AccountCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '_id') String id, String name, String type, int balance, String currency, CreditMeta? creditMeta, List<String> smsLastFour
});


@override $CreditMetaCopyWith<$Res>? get creditMeta;

}
/// @nodoc
class __$AccountCopyWithImpl<$Res>
    implements _$AccountCopyWith<$Res> {
  __$AccountCopyWithImpl(this._self, this._then);

  final _Account _self;
  final $Res Function(_Account) _then;

/// Create a copy of Account
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? type = null,Object? balance = null,Object? currency = null,Object? creditMeta = freezed,Object? smsLastFour = null,}) {
  return _then(_Account(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,balance: null == balance ? _self.balance : balance // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,creditMeta: freezed == creditMeta ? _self.creditMeta : creditMeta // ignore: cast_nullable_to_non_nullable
as CreditMeta?,smsLastFour: null == smsLastFour ? _self._smsLastFour : smsLastFour // ignore: cast_nullable_to_non_nullable
as List<String>,
  ));
}

/// Create a copy of Account
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CreditMetaCopyWith<$Res>? get creditMeta {
    if (_self.creditMeta == null) {
    return null;
  }

  return $CreditMetaCopyWith<$Res>(_self.creditMeta!, (value) {
    return _then(_self.copyWith(creditMeta: value));
  });
}
}


/// @nodoc
mixin _$CreditMeta {

 String? get network; String? get lastFourDigits; String? get cardholderName; int? get creditLimit;
/// Create a copy of CreditMeta
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CreditMetaCopyWith<CreditMeta> get copyWith => _$CreditMetaCopyWithImpl<CreditMeta>(this as CreditMeta, _$identity);

  /// Serializes this CreditMeta to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CreditMeta;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CreditMeta&&(identical(other.network, _this.network) || other.network == _this.network)&&(identical(other.lastFourDigits, _this.lastFourDigits) || other.lastFourDigits == _this.lastFourDigits)&&(identical(other.cardholderName, _this.cardholderName) || other.cardholderName == _this.cardholderName)&&(identical(other.creditLimit, _this.creditLimit) || other.creditLimit == _this.creditLimit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CreditMeta;
  return Object.hash(runtimeType,_this.network,_this.lastFourDigits,_this.cardholderName,_this.creditLimit);
}

@override
String toString() {
  final _this = this as CreditMeta;
  return 'CreditMeta(network: ${_this.network}, lastFourDigits: ${_this.lastFourDigits}, cardholderName: ${_this.cardholderName}, creditLimit: ${_this.creditLimit})';
}


}

/// @nodoc
abstract mixin class $CreditMetaCopyWith<$Res>  {
  factory $CreditMetaCopyWith(CreditMeta value, $Res Function(CreditMeta) _then) = _$CreditMetaCopyWithImpl;
@useResult
$Res call({
 String? network, String? lastFourDigits, String? cardholderName, int? creditLimit
});




}
/// @nodoc
class _$CreditMetaCopyWithImpl<$Res>
    implements $CreditMetaCopyWith<$Res> {
  _$CreditMetaCopyWithImpl(this._self, this._then);

  final CreditMeta _self;
  final $Res Function(CreditMeta) _then;

/// Create a copy of CreditMeta
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? network = freezed,Object? lastFourDigits = freezed,Object? cardholderName = freezed,Object? creditLimit = freezed,}) {
  return _then(CreditMeta(
network: freezed == network ? _self.network : network // ignore: cast_nullable_to_non_nullable
as String?,lastFourDigits: freezed == lastFourDigits ? _self.lastFourDigits : lastFourDigits // ignore: cast_nullable_to_non_nullable
as String?,cardholderName: freezed == cardholderName ? _self.cardholderName : cardholderName // ignore: cast_nullable_to_non_nullable
as String?,creditLimit: freezed == creditLimit ? _self.creditLimit : creditLimit // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

}


/// Adds pattern-matching-related methods to [CreditMeta].
extension CreditMetaPatterns on CreditMeta {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CreditMeta value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CreditMeta() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CreditMeta value)  $default,){
final _that = this;
switch (_that) {
case _CreditMeta():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CreditMeta value)?  $default,){
final _that = this;
switch (_that) {
case _CreditMeta() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String? network,  String? lastFourDigits,  String? cardholderName,  int? creditLimit)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CreditMeta() when $default != null:
return $default(_that.network,_that.lastFourDigits,_that.cardholderName,_that.creditLimit);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String? network,  String? lastFourDigits,  String? cardholderName,  int? creditLimit)  $default,) {final _that = this;
switch (_that) {
case _CreditMeta():
return $default(_that.network,_that.lastFourDigits,_that.cardholderName,_that.creditLimit);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String? network,  String? lastFourDigits,  String? cardholderName,  int? creditLimit)?  $default,) {final _that = this;
switch (_that) {
case _CreditMeta() when $default != null:
return $default(_that.network,_that.lastFourDigits,_that.cardholderName,_that.creditLimit);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CreditMeta implements CreditMeta {
  const _CreditMeta({this.network, this.lastFourDigits, this.cardholderName, this.creditLimit});
  factory _CreditMeta.fromJson(Map<String, dynamic> json) => _$CreditMetaFromJson(json);

@override final  String? network;
@override final  String? lastFourDigits;
@override final  String? cardholderName;
@override final  int? creditLimit;

/// Create a copy of CreditMeta
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CreditMetaCopyWith<_CreditMeta> get copyWith => __$CreditMetaCopyWithImpl<_CreditMeta>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CreditMetaToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CreditMeta&&(identical(other.network, network) || other.network == network)&&(identical(other.lastFourDigits, lastFourDigits) || other.lastFourDigits == lastFourDigits)&&(identical(other.cardholderName, cardholderName) || other.cardholderName == cardholderName)&&(identical(other.creditLimit, creditLimit) || other.creditLimit == creditLimit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,network,lastFourDigits,cardholderName,creditLimit);
}

@override
String toString() {
    return 'CreditMeta(network: $network, lastFourDigits: $lastFourDigits, cardholderName: $cardholderName, creditLimit: $creditLimit)';
}


}

/// @nodoc
abstract mixin class _$CreditMetaCopyWith<$Res> implements $CreditMetaCopyWith<$Res> {
  factory _$CreditMetaCopyWith(_CreditMeta value, $Res Function(_CreditMeta) _then) = __$CreditMetaCopyWithImpl;
@override @useResult
$Res call({
 String? network, String? lastFourDigits, String? cardholderName, int? creditLimit
});




}
/// @nodoc
class __$CreditMetaCopyWithImpl<$Res>
    implements _$CreditMetaCopyWith<$Res> {
  __$CreditMetaCopyWithImpl(this._self, this._then);

  final _CreditMeta _self;
  final $Res Function(_CreditMeta) _then;

/// Create a copy of CreditMeta
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? network = freezed,Object? lastFourDigits = freezed,Object? cardholderName = freezed,Object? creditLimit = freezed,}) {
  return _then(_CreditMeta(
network: freezed == network ? _self.network : network // ignore: cast_nullable_to_non_nullable
as String?,lastFourDigits: freezed == lastFourDigits ? _self.lastFourDigits : lastFourDigits // ignore: cast_nullable_to_non_nullable
as String?,cardholderName: freezed == cardholderName ? _self.cardholderName : cardholderName // ignore: cast_nullable_to_non_nullable
as String?,creditLimit: freezed == creditLimit ? _self.creditLimit : creditLimit // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}


}


/// @nodoc
mixin _$MonthlyStats {

 int get income; int get expense; int get net;
/// Create a copy of MonthlyStats
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MonthlyStatsCopyWith<MonthlyStats> get copyWith => _$MonthlyStatsCopyWithImpl<MonthlyStats>(this as MonthlyStats, _$identity);

  /// Serializes this MonthlyStats to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as MonthlyStats;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MonthlyStats&&(identical(other.income, _this.income) || other.income == _this.income)&&(identical(other.expense, _this.expense) || other.expense == _this.expense)&&(identical(other.net, _this.net) || other.net == _this.net));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as MonthlyStats;
  return Object.hash(runtimeType,_this.income,_this.expense,_this.net);
}

@override
String toString() {
  final _this = this as MonthlyStats;
  return 'MonthlyStats(income: ${_this.income}, expense: ${_this.expense}, net: ${_this.net})';
}


}

/// @nodoc
abstract mixin class $MonthlyStatsCopyWith<$Res>  {
  factory $MonthlyStatsCopyWith(MonthlyStats value, $Res Function(MonthlyStats) _then) = _$MonthlyStatsCopyWithImpl;
@useResult
$Res call({
 int income, int expense, int net
});




}
/// @nodoc
class _$MonthlyStatsCopyWithImpl<$Res>
    implements $MonthlyStatsCopyWith<$Res> {
  _$MonthlyStatsCopyWithImpl(this._self, this._then);

  final MonthlyStats _self;
  final $Res Function(MonthlyStats) _then;

/// Create a copy of MonthlyStats
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? income = null,Object? expense = null,Object? net = null,}) {
  return _then(MonthlyStats(
income: null == income ? _self.income : income // ignore: cast_nullable_to_non_nullable
as int,expense: null == expense ? _self.expense : expense // ignore: cast_nullable_to_non_nullable
as int,net: null == net ? _self.net : net // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [MonthlyStats].
extension MonthlyStatsPatterns on MonthlyStats {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _MonthlyStats value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _MonthlyStats() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _MonthlyStats value)  $default,){
final _that = this;
switch (_that) {
case _MonthlyStats():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _MonthlyStats value)?  $default,){
final _that = this;
switch (_that) {
case _MonthlyStats() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int income,  int expense,  int net)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _MonthlyStats() when $default != null:
return $default(_that.income,_that.expense,_that.net);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int income,  int expense,  int net)  $default,) {final _that = this;
switch (_that) {
case _MonthlyStats():
return $default(_that.income,_that.expense,_that.net);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int income,  int expense,  int net)?  $default,) {final _that = this;
switch (_that) {
case _MonthlyStats() when $default != null:
return $default(_that.income,_that.expense,_that.net);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _MonthlyStats implements MonthlyStats {
  const _MonthlyStats({this.income = 0, this.expense = 0, this.net = 0});
  factory _MonthlyStats.fromJson(Map<String, dynamic> json) => _$MonthlyStatsFromJson(json);

@override@JsonKey() final  int income;
@override@JsonKey() final  int expense;
@override@JsonKey() final  int net;

/// Create a copy of MonthlyStats
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MonthlyStatsCopyWith<_MonthlyStats> get copyWith => __$MonthlyStatsCopyWithImpl<_MonthlyStats>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$MonthlyStatsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _MonthlyStats&&(identical(other.income, income) || other.income == income)&&(identical(other.expense, expense) || other.expense == expense)&&(identical(other.net, net) || other.net == net));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,income,expense,net);
}

@override
String toString() {
    return 'MonthlyStats(income: $income, expense: $expense, net: $net)';
}


}

/// @nodoc
abstract mixin class _$MonthlyStatsCopyWith<$Res> implements $MonthlyStatsCopyWith<$Res> {
  factory _$MonthlyStatsCopyWith(_MonthlyStats value, $Res Function(_MonthlyStats) _then) = __$MonthlyStatsCopyWithImpl;
@override @useResult
$Res call({
 int income, int expense, int net
});




}
/// @nodoc
class __$MonthlyStatsCopyWithImpl<$Res>
    implements _$MonthlyStatsCopyWith<$Res> {
  __$MonthlyStatsCopyWithImpl(this._self, this._then);

  final _MonthlyStats _self;
  final $Res Function(_MonthlyStats) _then;

/// Create a copy of MonthlyStats
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? income = null,Object? expense = null,Object? net = null,}) {
  return _then(_MonthlyStats(
income: null == income ? _self.income : income // ignore: cast_nullable_to_non_nullable
as int,expense: null == expense ? _self.expense : expense // ignore: cast_nullable_to_non_nullable
as int,net: null == net ? _self.net : net // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$Summary {

 List<Account> get accounts; MonthlyStats get stats; String? get userName;
/// Create a copy of Summary
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SummaryCopyWith<Summary> get copyWith => _$SummaryCopyWithImpl<Summary>(this as Summary, _$identity);

  /// Serializes this Summary to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Summary;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Summary&&const DeepCollectionEquality().equals(other.accounts, _this.accounts)&&(identical(other.stats, _this.stats) || other.stats == _this.stats)&&(identical(other.userName, _this.userName) || other.userName == _this.userName));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Summary;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.accounts),_this.stats,_this.userName);
}

@override
String toString() {
  final _this = this as Summary;
  return 'Summary(accounts: ${_this.accounts}, stats: ${_this.stats}, userName: ${_this.userName})';
}


}

/// @nodoc
abstract mixin class $SummaryCopyWith<$Res>  {
  factory $SummaryCopyWith(Summary value, $Res Function(Summary) _then) = _$SummaryCopyWithImpl;
@useResult
$Res call({
 List<Account> accounts, MonthlyStats stats, String? userName
});


$MonthlyStatsCopyWith<$Res> get stats;

}
/// @nodoc
class _$SummaryCopyWithImpl<$Res>
    implements $SummaryCopyWith<$Res> {
  _$SummaryCopyWithImpl(this._self, this._then);

  final Summary _self;
  final $Res Function(Summary) _then;

/// Create a copy of Summary
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? accounts = null,Object? stats = null,Object? userName = freezed,}) {
  return _then(Summary(
accounts: null == accounts ? _self.accounts : accounts // ignore: cast_nullable_to_non_nullable
as List<Account>,stats: null == stats ? _self.stats : stats // ignore: cast_nullable_to_non_nullable
as MonthlyStats,userName: freezed == userName ? _self.userName : userName // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}
/// Create a copy of Summary
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$MonthlyStatsCopyWith<$Res> get stats {
  
  return $MonthlyStatsCopyWith<$Res>(_self.stats, (value) {
    return _then(_self.copyWith(stats: value));
  });
}
}


/// Adds pattern-matching-related methods to [Summary].
extension SummaryPatterns on Summary {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Summary value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Summary() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Summary value)  $default,){
final _that = this;
switch (_that) {
case _Summary():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Summary value)?  $default,){
final _that = this;
switch (_that) {
case _Summary() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<Account> accounts,  MonthlyStats stats,  String? userName)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Summary() when $default != null:
return $default(_that.accounts,_that.stats,_that.userName);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<Account> accounts,  MonthlyStats stats,  String? userName)  $default,) {final _that = this;
switch (_that) {
case _Summary():
return $default(_that.accounts,_that.stats,_that.userName);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<Account> accounts,  MonthlyStats stats,  String? userName)?  $default,) {final _that = this;
switch (_that) {
case _Summary() when $default != null:
return $default(_that.accounts,_that.stats,_that.userName);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Summary implements Summary {
  const _Summary({ List<Account> accounts = const <Account>[], this.stats = const MonthlyStats(), this.userName}): _accounts = accounts;
  factory _Summary.fromJson(Map<String, dynamic> json) => _$SummaryFromJson(json);

 final  List<Account> _accounts;
@override@JsonKey() List<Account> get accounts {
  if (_accounts is EqualUnmodifiableListView) return _accounts;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_accounts);
}

@override@JsonKey() final  MonthlyStats stats;
@override final  String? userName;

/// Create a copy of Summary
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SummaryCopyWith<_Summary> get copyWith => __$SummaryCopyWithImpl<_Summary>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SummaryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Summary&&const DeepCollectionEquality().equals(other.accounts, _accounts)&&(identical(other.stats, stats) || other.stats == stats)&&(identical(other.userName, userName) || other.userName == userName));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_accounts),stats,userName);
}

@override
String toString() {
    return 'Summary(accounts: $accounts, stats: $stats, userName: $userName)';
}


}

/// @nodoc
abstract mixin class _$SummaryCopyWith<$Res> implements $SummaryCopyWith<$Res> {
  factory _$SummaryCopyWith(_Summary value, $Res Function(_Summary) _then) = __$SummaryCopyWithImpl;
@override @useResult
$Res call({
 List<Account> accounts, MonthlyStats stats, String? userName
});


@override $MonthlyStatsCopyWith<$Res> get stats;

}
/// @nodoc
class __$SummaryCopyWithImpl<$Res>
    implements _$SummaryCopyWith<$Res> {
  __$SummaryCopyWithImpl(this._self, this._then);

  final _Summary _self;
  final $Res Function(_Summary) _then;

/// Create a copy of Summary
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? accounts = null,Object? stats = null,Object? userName = freezed,}) {
  return _then(_Summary(
accounts: null == accounts ? _self._accounts : accounts // ignore: cast_nullable_to_non_nullable
as List<Account>,stats: null == stats ? _self.stats : stats // ignore: cast_nullable_to_non_nullable
as MonthlyStats,userName: freezed == userName ? _self.userName : userName // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

/// Create a copy of Summary
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$MonthlyStatsCopyWith<$Res> get stats {
  
  return $MonthlyStatsCopyWith<$Res>(_self.stats, (value) {
    return _then(_self.copyWith(stats: value));
  });
}
}


/// @nodoc
mixin _$LedgerTransaction {

@JsonKey(name: '_id') String get id; String get account; String get type; int get amount; String get currency; String get category; String get description; DateTime get date; String get source; String? get transferTo; bool? get deductible; List<String> get tags; List<String> get attachments; String? get splitGroupId; String? get recurringId; int? get originalAmount; String? get originalCurrency; int? get originalExponent; num? get rate; DateTime? get rateDate; String? get rateSource;
/// Create a copy of LedgerTransaction
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LedgerTransactionCopyWith<LedgerTransaction> get copyWith => _$LedgerTransactionCopyWithImpl<LedgerTransaction>(this as LedgerTransaction, _$identity);

  /// Serializes this LedgerTransaction to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as LedgerTransaction;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LedgerTransaction&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.account, _this.account) || other.account == _this.account)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.amount, _this.amount) || other.amount == _this.amount)&&(identical(other.currency, _this.currency) || other.currency == _this.currency)&&(identical(other.category, _this.category) || other.category == _this.category)&&(identical(other.description, _this.description) || other.description == _this.description)&&(identical(other.date, _this.date) || other.date == _this.date)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.transferTo, _this.transferTo) || other.transferTo == _this.transferTo)&&(identical(other.deductible, _this.deductible) || other.deductible == _this.deductible)&&const DeepCollectionEquality().equals(other.tags, _this.tags)&&const DeepCollectionEquality().equals(other.attachments, _this.attachments)&&(identical(other.splitGroupId, _this.splitGroupId) || other.splitGroupId == _this.splitGroupId)&&(identical(other.recurringId, _this.recurringId) || other.recurringId == _this.recurringId)&&(identical(other.originalAmount, _this.originalAmount) || other.originalAmount == _this.originalAmount)&&(identical(other.originalCurrency, _this.originalCurrency) || other.originalCurrency == _this.originalCurrency)&&(identical(other.originalExponent, _this.originalExponent) || other.originalExponent == _this.originalExponent)&&(identical(other.rate, _this.rate) || other.rate == _this.rate)&&(identical(other.rateDate, _this.rateDate) || other.rateDate == _this.rateDate)&&(identical(other.rateSource, _this.rateSource) || other.rateSource == _this.rateSource));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as LedgerTransaction;
  return Object.hashAll([runtimeType,_this.id,_this.account,_this.type,_this.amount,_this.currency,_this.category,_this.description,_this.date,_this.source,_this.transferTo,_this.deductible,const DeepCollectionEquality().hash(_this.tags),const DeepCollectionEquality().hash(_this.attachments),_this.splitGroupId,_this.recurringId,_this.originalAmount,_this.originalCurrency,_this.originalExponent,_this.rate,_this.rateDate,_this.rateSource]);
}

@override
String toString() {
  final _this = this as LedgerTransaction;
  return 'LedgerTransaction(id: ${_this.id}, account: ${_this.account}, type: ${_this.type}, amount: ${_this.amount}, currency: ${_this.currency}, category: ${_this.category}, description: ${_this.description}, date: ${_this.date}, source: ${_this.source}, transferTo: ${_this.transferTo}, deductible: ${_this.deductible}, tags: ${_this.tags}, attachments: ${_this.attachments}, splitGroupId: ${_this.splitGroupId}, recurringId: ${_this.recurringId}, originalAmount: ${_this.originalAmount}, originalCurrency: ${_this.originalCurrency}, originalExponent: ${_this.originalExponent}, rate: ${_this.rate}, rateDate: ${_this.rateDate}, rateSource: ${_this.rateSource})';
}


}

/// @nodoc
abstract mixin class $LedgerTransactionCopyWith<$Res>  {
  factory $LedgerTransactionCopyWith(LedgerTransaction value, $Res Function(LedgerTransaction) _then) = _$LedgerTransactionCopyWithImpl;
@useResult
$Res call({
@JsonKey(name: '_id') String id, String account, String type, int amount, String currency, String category, String description, DateTime date, String source, String? transferTo, bool? deductible, List<String> tags, List<String> attachments, String? splitGroupId, String? recurringId, int? originalAmount, String? originalCurrency, int? originalExponent, num? rate, DateTime? rateDate, String? rateSource
});




}
/// @nodoc
class _$LedgerTransactionCopyWithImpl<$Res>
    implements $LedgerTransactionCopyWith<$Res> {
  _$LedgerTransactionCopyWithImpl(this._self, this._then);

  final LedgerTransaction _self;
  final $Res Function(LedgerTransaction) _then;

/// Create a copy of LedgerTransaction
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? account = null,Object? type = null,Object? amount = null,Object? currency = null,Object? category = null,Object? description = null,Object? date = null,Object? source = null,Object? transferTo = freezed,Object? deductible = freezed,Object? tags = null,Object? attachments = null,Object? splitGroupId = freezed,Object? recurringId = freezed,Object? originalAmount = freezed,Object? originalCurrency = freezed,Object? originalExponent = freezed,Object? rate = freezed,Object? rateDate = freezed,Object? rateSource = freezed,}) {
  return _then(LedgerTransaction(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,account: null == account ? _self.account : account // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as DateTime,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,transferTo: freezed == transferTo ? _self.transferTo : transferTo // ignore: cast_nullable_to_non_nullable
as String?,deductible: freezed == deductible ? _self.deductible : deductible // ignore: cast_nullable_to_non_nullable
as bool?,tags: null == tags ? _self.tags : tags // ignore: cast_nullable_to_non_nullable
as List<String>,attachments: null == attachments ? _self.attachments : attachments // ignore: cast_nullable_to_non_nullable
as List<String>,splitGroupId: freezed == splitGroupId ? _self.splitGroupId : splitGroupId // ignore: cast_nullable_to_non_nullable
as String?,recurringId: freezed == recurringId ? _self.recurringId : recurringId // ignore: cast_nullable_to_non_nullable
as String?,originalAmount: freezed == originalAmount ? _self.originalAmount : originalAmount // ignore: cast_nullable_to_non_nullable
as int?,originalCurrency: freezed == originalCurrency ? _self.originalCurrency : originalCurrency // ignore: cast_nullable_to_non_nullable
as String?,originalExponent: freezed == originalExponent ? _self.originalExponent : originalExponent // ignore: cast_nullable_to_non_nullable
as int?,rate: freezed == rate ? _self.rate : rate // ignore: cast_nullable_to_non_nullable
as num?,rateDate: freezed == rateDate ? _self.rateDate : rateDate // ignore: cast_nullable_to_non_nullable
as DateTime?,rateSource: freezed == rateSource ? _self.rateSource : rateSource // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [LedgerTransaction].
extension LedgerTransactionPatterns on LedgerTransaction {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _LedgerTransaction value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _LedgerTransaction() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _LedgerTransaction value)  $default,){
final _that = this;
switch (_that) {
case _LedgerTransaction():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _LedgerTransaction value)?  $default,){
final _that = this;
switch (_that) {
case _LedgerTransaction() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String account,  String type,  int amount,  String currency,  String category,  String description,  DateTime date,  String source,  String? transferTo,  bool? deductible,  List<String> tags,  List<String> attachments,  String? splitGroupId,  String? recurringId,  int? originalAmount,  String? originalCurrency,  int? originalExponent,  num? rate,  DateTime? rateDate,  String? rateSource)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _LedgerTransaction() when $default != null:
return $default(_that.id,_that.account,_that.type,_that.amount,_that.currency,_that.category,_that.description,_that.date,_that.source,_that.transferTo,_that.deductible,_that.tags,_that.attachments,_that.splitGroupId,_that.recurringId,_that.originalAmount,_that.originalCurrency,_that.originalExponent,_that.rate,_that.rateDate,_that.rateSource);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(name: '_id')  String id,  String account,  String type,  int amount,  String currency,  String category,  String description,  DateTime date,  String source,  String? transferTo,  bool? deductible,  List<String> tags,  List<String> attachments,  String? splitGroupId,  String? recurringId,  int? originalAmount,  String? originalCurrency,  int? originalExponent,  num? rate,  DateTime? rateDate,  String? rateSource)  $default,) {final _that = this;
switch (_that) {
case _LedgerTransaction():
return $default(_that.id,_that.account,_that.type,_that.amount,_that.currency,_that.category,_that.description,_that.date,_that.source,_that.transferTo,_that.deductible,_that.tags,_that.attachments,_that.splitGroupId,_that.recurringId,_that.originalAmount,_that.originalCurrency,_that.originalExponent,_that.rate,_that.rateDate,_that.rateSource);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(name: '_id')  String id,  String account,  String type,  int amount,  String currency,  String category,  String description,  DateTime date,  String source,  String? transferTo,  bool? deductible,  List<String> tags,  List<String> attachments,  String? splitGroupId,  String? recurringId,  int? originalAmount,  String? originalCurrency,  int? originalExponent,  num? rate,  DateTime? rateDate,  String? rateSource)?  $default,) {final _that = this;
switch (_that) {
case _LedgerTransaction() when $default != null:
return $default(_that.id,_that.account,_that.type,_that.amount,_that.currency,_that.category,_that.description,_that.date,_that.source,_that.transferTo,_that.deductible,_that.tags,_that.attachments,_that.splitGroupId,_that.recurringId,_that.originalAmount,_that.originalCurrency,_that.originalExponent,_that.rate,_that.rateDate,_that.rateSource);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _LedgerTransaction implements LedgerTransaction {
  const _LedgerTransaction({@JsonKey(name: '_id') required this.id, required this.account, required this.type, required this.amount, this.currency = 'INR', this.category = 'other', this.description = '', required this.date, this.source = 'manual', this.transferTo, this.deductible,  List<String> tags = const <String>[],  List<String> attachments = const <String>[], this.splitGroupId, this.recurringId, this.originalAmount, this.originalCurrency, this.originalExponent, this.rate, this.rateDate, this.rateSource}): _tags = tags,_attachments = attachments;
  factory _LedgerTransaction.fromJson(Map<String, dynamic> json) => _$LedgerTransactionFromJson(json);

@override@JsonKey(name: '_id') final  String id;
@override final  String account;
@override final  String type;
@override final  int amount;
@override@JsonKey() final  String currency;
@override@JsonKey() final  String category;
@override@JsonKey() final  String description;
@override final  DateTime date;
@override@JsonKey() final  String source;
@override final  String? transferTo;
@override final  bool? deductible;
 final  List<String> _tags;
@override@JsonKey() List<String> get tags {
  if (_tags is EqualUnmodifiableListView) return _tags;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_tags);
}

 final  List<String> _attachments;
@override@JsonKey() List<String> get attachments {
  if (_attachments is EqualUnmodifiableListView) return _attachments;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_attachments);
}

@override final  String? splitGroupId;
@override final  String? recurringId;
@override final  int? originalAmount;
@override final  String? originalCurrency;
@override final  int? originalExponent;
@override final  num? rate;
@override final  DateTime? rateDate;
@override final  String? rateSource;

/// Create a copy of LedgerTransaction
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$LedgerTransactionCopyWith<_LedgerTransaction> get copyWith => __$LedgerTransactionCopyWithImpl<_LedgerTransaction>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$LedgerTransactionToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _LedgerTransaction&&(identical(other.id, id) || other.id == id)&&(identical(other.account, account) || other.account == account)&&(identical(other.type, type) || other.type == type)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.currency, currency) || other.currency == currency)&&(identical(other.category, category) || other.category == category)&&(identical(other.description, description) || other.description == description)&&(identical(other.date, date) || other.date == date)&&(identical(other.source, source) || other.source == source)&&(identical(other.transferTo, transferTo) || other.transferTo == transferTo)&&(identical(other.deductible, deductible) || other.deductible == deductible)&&const DeepCollectionEquality().equals(other.tags, _tags)&&const DeepCollectionEquality().equals(other.attachments, _attachments)&&(identical(other.splitGroupId, splitGroupId) || other.splitGroupId == splitGroupId)&&(identical(other.recurringId, recurringId) || other.recurringId == recurringId)&&(identical(other.originalAmount, originalAmount) || other.originalAmount == originalAmount)&&(identical(other.originalCurrency, originalCurrency) || other.originalCurrency == originalCurrency)&&(identical(other.originalExponent, originalExponent) || other.originalExponent == originalExponent)&&(identical(other.rate, rate) || other.rate == rate)&&(identical(other.rateDate, rateDate) || other.rateDate == rateDate)&&(identical(other.rateSource, rateSource) || other.rateSource == rateSource));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hashAll([runtimeType,id,account,type,amount,currency,category,description,date,source,transferTo,deductible,const DeepCollectionEquality().hash(_tags),const DeepCollectionEquality().hash(_attachments),splitGroupId,recurringId,originalAmount,originalCurrency,originalExponent,rate,rateDate,rateSource]);
}

@override
String toString() {
    return 'LedgerTransaction(id: $id, account: $account, type: $type, amount: $amount, currency: $currency, category: $category, description: $description, date: $date, source: $source, transferTo: $transferTo, deductible: $deductible, tags: $tags, attachments: $attachments, splitGroupId: $splitGroupId, recurringId: $recurringId, originalAmount: $originalAmount, originalCurrency: $originalCurrency, originalExponent: $originalExponent, rate: $rate, rateDate: $rateDate, rateSource: $rateSource)';
}


}

/// @nodoc
abstract mixin class _$LedgerTransactionCopyWith<$Res> implements $LedgerTransactionCopyWith<$Res> {
  factory _$LedgerTransactionCopyWith(_LedgerTransaction value, $Res Function(_LedgerTransaction) _then) = __$LedgerTransactionCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(name: '_id') String id, String account, String type, int amount, String currency, String category, String description, DateTime date, String source, String? transferTo, bool? deductible, List<String> tags, List<String> attachments, String? splitGroupId, String? recurringId, int? originalAmount, String? originalCurrency, int? originalExponent, num? rate, DateTime? rateDate, String? rateSource
});




}
/// @nodoc
class __$LedgerTransactionCopyWithImpl<$Res>
    implements _$LedgerTransactionCopyWith<$Res> {
  __$LedgerTransactionCopyWithImpl(this._self, this._then);

  final _LedgerTransaction _self;
  final $Res Function(_LedgerTransaction) _then;

/// Create a copy of LedgerTransaction
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? account = null,Object? type = null,Object? amount = null,Object? currency = null,Object? category = null,Object? description = null,Object? date = null,Object? source = null,Object? transferTo = freezed,Object? deductible = freezed,Object? tags = null,Object? attachments = null,Object? splitGroupId = freezed,Object? recurringId = freezed,Object? originalAmount = freezed,Object? originalCurrency = freezed,Object? originalExponent = freezed,Object? rate = freezed,Object? rateDate = freezed,Object? rateSource = freezed,}) {
  return _then(_LedgerTransaction(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,account: null == account ? _self.account : account // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int,currency: null == currency ? _self.currency : currency // ignore: cast_nullable_to_non_nullable
as String,category: null == category ? _self.category : category // ignore: cast_nullable_to_non_nullable
as String,description: null == description ? _self.description : description // ignore: cast_nullable_to_non_nullable
as String,date: null == date ? _self.date : date // ignore: cast_nullable_to_non_nullable
as DateTime,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,transferTo: freezed == transferTo ? _self.transferTo : transferTo // ignore: cast_nullable_to_non_nullable
as String?,deductible: freezed == deductible ? _self.deductible : deductible // ignore: cast_nullable_to_non_nullable
as bool?,tags: null == tags ? _self._tags : tags // ignore: cast_nullable_to_non_nullable
as List<String>,attachments: null == attachments ? _self._attachments : attachments // ignore: cast_nullable_to_non_nullable
as List<String>,splitGroupId: freezed == splitGroupId ? _self.splitGroupId : splitGroupId // ignore: cast_nullable_to_non_nullable
as String?,recurringId: freezed == recurringId ? _self.recurringId : recurringId // ignore: cast_nullable_to_non_nullable
as String?,originalAmount: freezed == originalAmount ? _self.originalAmount : originalAmount // ignore: cast_nullable_to_non_nullable
as int?,originalCurrency: freezed == originalCurrency ? _self.originalCurrency : originalCurrency // ignore: cast_nullable_to_non_nullable
as String?,originalExponent: freezed == originalExponent ? _self.originalExponent : originalExponent // ignore: cast_nullable_to_non_nullable
as int?,rate: freezed == rate ? _self.rate : rate // ignore: cast_nullable_to_non_nullable
as num?,rateDate: freezed == rateDate ? _self.rateDate : rateDate // ignore: cast_nullable_to_non_nullable
as DateTime?,rateSource: freezed == rateSource ? _self.rateSource : rateSource // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$TransactionPage {

 List<LedgerTransaction> get data; int get total; int get skip; int get limit;
/// Create a copy of TransactionPage
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$TransactionPageCopyWith<TransactionPage> get copyWith => _$TransactionPageCopyWithImpl<TransactionPage>(this as TransactionPage, _$identity);

  /// Serializes this TransactionPage to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as TransactionPage;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TransactionPage&&const DeepCollectionEquality().equals(other.data, _this.data)&&(identical(other.total, _this.total) || other.total == _this.total)&&(identical(other.skip, _this.skip) || other.skip == _this.skip)&&(identical(other.limit, _this.limit) || other.limit == _this.limit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TransactionPage;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.data),_this.total,_this.skip,_this.limit);
}

@override
String toString() {
  final _this = this as TransactionPage;
  return 'TransactionPage(data: ${_this.data}, total: ${_this.total}, skip: ${_this.skip}, limit: ${_this.limit})';
}


}

/// @nodoc
abstract mixin class $TransactionPageCopyWith<$Res>  {
  factory $TransactionPageCopyWith(TransactionPage value, $Res Function(TransactionPage) _then) = _$TransactionPageCopyWithImpl;
@useResult
$Res call({
 List<LedgerTransaction> data, int total, int skip, int limit
});




}
/// @nodoc
class _$TransactionPageCopyWithImpl<$Res>
    implements $TransactionPageCopyWith<$Res> {
  _$TransactionPageCopyWithImpl(this._self, this._then);

  final TransactionPage _self;
  final $Res Function(TransactionPage) _then;

/// Create a copy of TransactionPage
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? data = null,Object? total = null,Object? skip = null,Object? limit = null,}) {
  return _then(TransactionPage(
data: null == data ? _self.data : data // ignore: cast_nullable_to_non_nullable
as List<LedgerTransaction>,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,skip: null == skip ? _self.skip : skip // ignore: cast_nullable_to_non_nullable
as int,limit: null == limit ? _self.limit : limit // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [TransactionPage].
extension TransactionPagePatterns on TransactionPage {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _TransactionPage value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _TransactionPage() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _TransactionPage value)  $default,){
final _that = this;
switch (_that) {
case _TransactionPage():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _TransactionPage value)?  $default,){
final _that = this;
switch (_that) {
case _TransactionPage() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<LedgerTransaction> data,  int total,  int skip,  int limit)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TransactionPage() when $default != null:
return $default(_that.data,_that.total,_that.skip,_that.limit);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<LedgerTransaction> data,  int total,  int skip,  int limit)  $default,) {final _that = this;
switch (_that) {
case _TransactionPage():
return $default(_that.data,_that.total,_that.skip,_that.limit);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<LedgerTransaction> data,  int total,  int skip,  int limit)?  $default,) {final _that = this;
switch (_that) {
case _TransactionPage() when $default != null:
return $default(_that.data,_that.total,_that.skip,_that.limit);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TransactionPage implements TransactionPage {
  const _TransactionPage({ List<LedgerTransaction> data = const <LedgerTransaction>[], this.total = 0, this.skip = 0, this.limit = 20}): _data = data;
  factory _TransactionPage.fromJson(Map<String, dynamic> json) => _$TransactionPageFromJson(json);

 final  List<LedgerTransaction> _data;
@override@JsonKey() List<LedgerTransaction> get data {
  if (_data is EqualUnmodifiableListView) return _data;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_data);
}

@override@JsonKey() final  int total;
@override@JsonKey() final  int skip;
@override@JsonKey() final  int limit;

/// Create a copy of TransactionPage
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$TransactionPageCopyWith<_TransactionPage> get copyWith => __$TransactionPageCopyWithImpl<_TransactionPage>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$TransactionPageToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TransactionPage&&const DeepCollectionEquality().equals(other.data, _data)&&(identical(other.total, total) || other.total == total)&&(identical(other.skip, skip) || other.skip == skip)&&(identical(other.limit, limit) || other.limit == limit));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_data),total,skip,limit);
}

@override
String toString() {
    return 'TransactionPage(data: $data, total: $total, skip: $skip, limit: $limit)';
}


}

/// @nodoc
abstract mixin class _$TransactionPageCopyWith<$Res> implements $TransactionPageCopyWith<$Res> {
  factory _$TransactionPageCopyWith(_TransactionPage value, $Res Function(_TransactionPage) _then) = __$TransactionPageCopyWithImpl;
@override @useResult
$Res call({
 List<LedgerTransaction> data, int total, int skip, int limit
});




}
/// @nodoc
class __$TransactionPageCopyWithImpl<$Res>
    implements _$TransactionPageCopyWith<$Res> {
  __$TransactionPageCopyWithImpl(this._self, this._then);

  final _TransactionPage _self;
  final $Res Function(_TransactionPage) _then;

/// Create a copy of TransactionPage
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? data = null,Object? total = null,Object? skip = null,Object? limit = null,}) {
  return _then(_TransactionPage(
data: null == data ? _self._data : data // ignore: cast_nullable_to_non_nullable
as List<LedgerTransaction>,total: null == total ? _self.total : total // ignore: cast_nullable_to_non_nullable
as int,skip: null == skip ? _self.skip : skip // ignore: cast_nullable_to_non_nullable
as int,limit: null == limit ? _self.limit : limit // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
