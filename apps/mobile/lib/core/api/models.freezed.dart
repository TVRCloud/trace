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
mixin _$CardDetails {

 String? get network; String? get nameOnCard; String? get lastFour; int? get creditLimit; int? get billDay; int? get dueDay; String? get creditLineId; bool get billTogether; String? get shareLimitWith;
/// Create a copy of CardDetails
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CardDetailsCopyWith<CardDetails> get copyWith => _$CardDetailsCopyWithImpl<CardDetails>(this as CardDetails, _$identity);

  /// Serializes this CardDetails to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as CardDetails;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is CardDetails&&(identical(other.network, _this.network) || other.network == _this.network)&&(identical(other.nameOnCard, _this.nameOnCard) || other.nameOnCard == _this.nameOnCard)&&(identical(other.lastFour, _this.lastFour) || other.lastFour == _this.lastFour)&&(identical(other.creditLimit, _this.creditLimit) || other.creditLimit == _this.creditLimit)&&(identical(other.billDay, _this.billDay) || other.billDay == _this.billDay)&&(identical(other.dueDay, _this.dueDay) || other.dueDay == _this.dueDay)&&(identical(other.creditLineId, _this.creditLineId) || other.creditLineId == _this.creditLineId)&&(identical(other.billTogether, _this.billTogether) || other.billTogether == _this.billTogether)&&(identical(other.shareLimitWith, _this.shareLimitWith) || other.shareLimitWith == _this.shareLimitWith));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as CardDetails;
  return Object.hash(runtimeType,_this.network,_this.nameOnCard,_this.lastFour,_this.creditLimit,_this.billDay,_this.dueDay,_this.creditLineId,_this.billTogether,_this.shareLimitWith);
}

@override
String toString() {
  final _this = this as CardDetails;
  return 'CardDetails(network: ${_this.network}, nameOnCard: ${_this.nameOnCard}, lastFour: ${_this.lastFour}, creditLimit: ${_this.creditLimit}, billDay: ${_this.billDay}, dueDay: ${_this.dueDay}, creditLineId: ${_this.creditLineId}, billTogether: ${_this.billTogether}, shareLimitWith: ${_this.shareLimitWith})';
}


}

/// @nodoc
abstract mixin class $CardDetailsCopyWith<$Res>  {
  factory $CardDetailsCopyWith(CardDetails value, $Res Function(CardDetails) _then) = _$CardDetailsCopyWithImpl;
@useResult
$Res call({
 String? network, String? nameOnCard, String? lastFour, int? creditLimit, int? billDay, int? dueDay, String? creditLineId, bool billTogether, String? shareLimitWith
});




}
/// @nodoc
class _$CardDetailsCopyWithImpl<$Res>
    implements $CardDetailsCopyWith<$Res> {
  _$CardDetailsCopyWithImpl(this._self, this._then);

  final CardDetails _self;
  final $Res Function(CardDetails) _then;

/// Create a copy of CardDetails
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? network = freezed,Object? nameOnCard = freezed,Object? lastFour = freezed,Object? creditLimit = freezed,Object? billDay = freezed,Object? dueDay = freezed,Object? creditLineId = freezed,Object? billTogether = null,Object? shareLimitWith = freezed,}) {
  return _then(CardDetails(
network: freezed == network ? _self.network : network // ignore: cast_nullable_to_non_nullable
as String?,nameOnCard: freezed == nameOnCard ? _self.nameOnCard : nameOnCard // ignore: cast_nullable_to_non_nullable
as String?,lastFour: freezed == lastFour ? _self.lastFour : lastFour // ignore: cast_nullable_to_non_nullable
as String?,creditLimit: freezed == creditLimit ? _self.creditLimit : creditLimit // ignore: cast_nullable_to_non_nullable
as int?,billDay: freezed == billDay ? _self.billDay : billDay // ignore: cast_nullable_to_non_nullable
as int?,dueDay: freezed == dueDay ? _self.dueDay : dueDay // ignore: cast_nullable_to_non_nullable
as int?,creditLineId: freezed == creditLineId ? _self.creditLineId : creditLineId // ignore: cast_nullable_to_non_nullable
as String?,billTogether: null == billTogether ? _self.billTogether : billTogether // ignore: cast_nullable_to_non_nullable
as bool,shareLimitWith: freezed == shareLimitWith ? _self.shareLimitWith : shareLimitWith // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [CardDetails].
extension CardDetailsPatterns on CardDetails {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _CardDetails value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _CardDetails() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _CardDetails value)  $default,){
final _that = this;
switch (_that) {
case _CardDetails():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _CardDetails value)?  $default,){
final _that = this;
switch (_that) {
case _CardDetails() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String? network,  String? nameOnCard,  String? lastFour,  int? creditLimit,  int? billDay,  int? dueDay,  String? creditLineId,  bool billTogether,  String? shareLimitWith)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _CardDetails() when $default != null:
return $default(_that.network,_that.nameOnCard,_that.lastFour,_that.creditLimit,_that.billDay,_that.dueDay,_that.creditLineId,_that.billTogether,_that.shareLimitWith);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String? network,  String? nameOnCard,  String? lastFour,  int? creditLimit,  int? billDay,  int? dueDay,  String? creditLineId,  bool billTogether,  String? shareLimitWith)  $default,) {final _that = this;
switch (_that) {
case _CardDetails():
return $default(_that.network,_that.nameOnCard,_that.lastFour,_that.creditLimit,_that.billDay,_that.dueDay,_that.creditLineId,_that.billTogether,_that.shareLimitWith);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String? network,  String? nameOnCard,  String? lastFour,  int? creditLimit,  int? billDay,  int? dueDay,  String? creditLineId,  bool billTogether,  String? shareLimitWith)?  $default,) {final _that = this;
switch (_that) {
case _CardDetails() when $default != null:
return $default(_that.network,_that.nameOnCard,_that.lastFour,_that.creditLimit,_that.billDay,_that.dueDay,_that.creditLineId,_that.billTogether,_that.shareLimitWith);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _CardDetails implements CardDetails {
  const _CardDetails({this.network, this.nameOnCard, this.lastFour, this.creditLimit, this.billDay, this.dueDay, this.creditLineId, this.billTogether = false, this.shareLimitWith});
  factory _CardDetails.fromJson(Map<String, dynamic> json) => _$CardDetailsFromJson(json);

@override final  String? network;
@override final  String? nameOnCard;
@override final  String? lastFour;
@override final  int? creditLimit;
@override final  int? billDay;
@override final  int? dueDay;
@override final  String? creditLineId;
@override@JsonKey() final  bool billTogether;
@override final  String? shareLimitWith;

/// Create a copy of CardDetails
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CardDetailsCopyWith<_CardDetails> get copyWith => __$CardDetailsCopyWithImpl<_CardDetails>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CardDetailsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _CardDetails&&(identical(other.network, network) || other.network == network)&&(identical(other.nameOnCard, nameOnCard) || other.nameOnCard == nameOnCard)&&(identical(other.lastFour, lastFour) || other.lastFour == lastFour)&&(identical(other.creditLimit, creditLimit) || other.creditLimit == creditLimit)&&(identical(other.billDay, billDay) || other.billDay == billDay)&&(identical(other.dueDay, dueDay) || other.dueDay == dueDay)&&(identical(other.creditLineId, creditLineId) || other.creditLineId == creditLineId)&&(identical(other.billTogether, billTogether) || other.billTogether == billTogether)&&(identical(other.shareLimitWith, shareLimitWith) || other.shareLimitWith == shareLimitWith));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,network,nameOnCard,lastFour,creditLimit,billDay,dueDay,creditLineId,billTogether,shareLimitWith);
}

@override
String toString() {
    return 'CardDetails(network: $network, nameOnCard: $nameOnCard, lastFour: $lastFour, creditLimit: $creditLimit, billDay: $billDay, dueDay: $dueDay, creditLineId: $creditLineId, billTogether: $billTogether, shareLimitWith: $shareLimitWith)';
}


}

/// @nodoc
abstract mixin class _$CardDetailsCopyWith<$Res> implements $CardDetailsCopyWith<$Res> {
  factory _$CardDetailsCopyWith(_CardDetails value, $Res Function(_CardDetails) _then) = __$CardDetailsCopyWithImpl;
@override @useResult
$Res call({
 String? network, String? nameOnCard, String? lastFour, int? creditLimit, int? billDay, int? dueDay, String? creditLineId, bool billTogether, String? shareLimitWith
});




}
/// @nodoc
class __$CardDetailsCopyWithImpl<$Res>
    implements _$CardDetailsCopyWith<$Res> {
  __$CardDetailsCopyWithImpl(this._self, this._then);

  final _CardDetails _self;
  final $Res Function(_CardDetails) _then;

/// Create a copy of CardDetails
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? network = freezed,Object? nameOnCard = freezed,Object? lastFour = freezed,Object? creditLimit = freezed,Object? billDay = freezed,Object? dueDay = freezed,Object? creditLineId = freezed,Object? billTogether = null,Object? shareLimitWith = freezed,}) {
  return _then(_CardDetails(
network: freezed == network ? _self.network : network // ignore: cast_nullable_to_non_nullable
as String?,nameOnCard: freezed == nameOnCard ? _self.nameOnCard : nameOnCard // ignore: cast_nullable_to_non_nullable
as String?,lastFour: freezed == lastFour ? _self.lastFour : lastFour // ignore: cast_nullable_to_non_nullable
as String?,creditLimit: freezed == creditLimit ? _self.creditLimit : creditLimit // ignore: cast_nullable_to_non_nullable
as int?,billDay: freezed == billDay ? _self.billDay : billDay // ignore: cast_nullable_to_non_nullable
as int?,dueDay: freezed == dueDay ? _self.dueDay : dueDay // ignore: cast_nullable_to_non_nullable
as int?,creditLineId: freezed == creditLineId ? _self.creditLineId : creditLineId // ignore: cast_nullable_to_non_nullable
as String?,billTogether: null == billTogether ? _self.billTogether : billTogether // ignore: cast_nullable_to_non_nullable
as bool,shareLimitWith: freezed == shareLimitWith ? _self.shareLimitWith : shareLimitWith // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$Account {

 String get id; String get name; String get type; int get openingBalance; int get balance; String? get color; int get sortOrder; int? get archivedAt; int get createdAt; int get updatedAt; bool get hasTransactions; CardDetails? get card; List<String> get matchDigits; String? get institution; bool get countsAsSavings;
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
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Account&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.openingBalance, _this.openingBalance) || other.openingBalance == _this.openingBalance)&&(identical(other.balance, _this.balance) || other.balance == _this.balance)&&(identical(other.color, _this.color) || other.color == _this.color)&&(identical(other.sortOrder, _this.sortOrder) || other.sortOrder == _this.sortOrder)&&(identical(other.archivedAt, _this.archivedAt) || other.archivedAt == _this.archivedAt)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.hasTransactions, _this.hasTransactions) || other.hasTransactions == _this.hasTransactions)&&(identical(other.card, _this.card) || other.card == _this.card)&&const DeepCollectionEquality().equals(other.matchDigits, _this.matchDigits)&&(identical(other.institution, _this.institution) || other.institution == _this.institution)&&(identical(other.countsAsSavings, _this.countsAsSavings) || other.countsAsSavings == _this.countsAsSavings));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Account;
  return Object.hash(runtimeType,_this.id,_this.name,_this.type,_this.openingBalance,_this.balance,_this.color,_this.sortOrder,_this.archivedAt,_this.createdAt,_this.updatedAt,_this.hasTransactions,_this.card,const DeepCollectionEquality().hash(_this.matchDigits),_this.institution,_this.countsAsSavings);
}

@override
String toString() {
  final _this = this as Account;
  return 'Account(id: ${_this.id}, name: ${_this.name}, type: ${_this.type}, openingBalance: ${_this.openingBalance}, balance: ${_this.balance}, color: ${_this.color}, sortOrder: ${_this.sortOrder}, archivedAt: ${_this.archivedAt}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt}, hasTransactions: ${_this.hasTransactions}, card: ${_this.card}, matchDigits: ${_this.matchDigits}, institution: ${_this.institution}, countsAsSavings: ${_this.countsAsSavings})';
}


}

/// @nodoc
abstract mixin class $AccountCopyWith<$Res>  {
  factory $AccountCopyWith(Account value, $Res Function(Account) _then) = _$AccountCopyWithImpl;
@useResult
$Res call({
 String id, String name, String type, int openingBalance, int balance, String? color, int sortOrder, int? archivedAt, int createdAt, int updatedAt, bool hasTransactions, CardDetails? card, List<String> matchDigits, String? institution, bool countsAsSavings
});


$CardDetailsCopyWith<$Res>? get card;

}
/// @nodoc
class _$AccountCopyWithImpl<$Res>
    implements $AccountCopyWith<$Res> {
  _$AccountCopyWithImpl(this._self, this._then);

  final Account _self;
  final $Res Function(Account) _then;

/// Create a copy of Account
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? type = null,Object? openingBalance = null,Object? balance = null,Object? color = freezed,Object? sortOrder = null,Object? archivedAt = freezed,Object? createdAt = null,Object? updatedAt = null,Object? hasTransactions = null,Object? card = freezed,Object? matchDigits = null,Object? institution = freezed,Object? countsAsSavings = null,}) {
  return _then(Account(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,openingBalance: null == openingBalance ? _self.openingBalance : openingBalance // ignore: cast_nullable_to_non_nullable
as int,balance: null == balance ? _self.balance : balance // ignore: cast_nullable_to_non_nullable
as int,color: freezed == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as String?,sortOrder: null == sortOrder ? _self.sortOrder : sortOrder // ignore: cast_nullable_to_non_nullable
as int,archivedAt: freezed == archivedAt ? _self.archivedAt : archivedAt // ignore: cast_nullable_to_non_nullable
as int?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as int,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as int,hasTransactions: null == hasTransactions ? _self.hasTransactions : hasTransactions // ignore: cast_nullable_to_non_nullable
as bool,card: freezed == card ? _self.card : card // ignore: cast_nullable_to_non_nullable
as CardDetails?,matchDigits: null == matchDigits ? _self.matchDigits : matchDigits // ignore: cast_nullable_to_non_nullable
as List<String>,institution: freezed == institution ? _self.institution : institution // ignore: cast_nullable_to_non_nullable
as String?,countsAsSavings: null == countsAsSavings ? _self.countsAsSavings : countsAsSavings // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}
/// Create a copy of Account
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CardDetailsCopyWith<$Res>? get card {
    if (_self.card == null) {
    return null;
  }

  return $CardDetailsCopyWith<$Res>(_self.card!, (value) {
    return _then(_self.copyWith(card: value));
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String name,  String type,  int openingBalance,  int balance,  String? color,  int sortOrder,  int? archivedAt,  int createdAt,  int updatedAt,  bool hasTransactions,  CardDetails? card,  List<String> matchDigits,  String? institution,  bool countsAsSavings)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Account() when $default != null:
return $default(_that.id,_that.name,_that.type,_that.openingBalance,_that.balance,_that.color,_that.sortOrder,_that.archivedAt,_that.createdAt,_that.updatedAt,_that.hasTransactions,_that.card,_that.matchDigits,_that.institution,_that.countsAsSavings);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String name,  String type,  int openingBalance,  int balance,  String? color,  int sortOrder,  int? archivedAt,  int createdAt,  int updatedAt,  bool hasTransactions,  CardDetails? card,  List<String> matchDigits,  String? institution,  bool countsAsSavings)  $default,) {final _that = this;
switch (_that) {
case _Account():
return $default(_that.id,_that.name,_that.type,_that.openingBalance,_that.balance,_that.color,_that.sortOrder,_that.archivedAt,_that.createdAt,_that.updatedAt,_that.hasTransactions,_that.card,_that.matchDigits,_that.institution,_that.countsAsSavings);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String name,  String type,  int openingBalance,  int balance,  String? color,  int sortOrder,  int? archivedAt,  int createdAt,  int updatedAt,  bool hasTransactions,  CardDetails? card,  List<String> matchDigits,  String? institution,  bool countsAsSavings)?  $default,) {final _that = this;
switch (_that) {
case _Account() when $default != null:
return $default(_that.id,_that.name,_that.type,_that.openingBalance,_that.balance,_that.color,_that.sortOrder,_that.archivedAt,_that.createdAt,_that.updatedAt,_that.hasTransactions,_that.card,_that.matchDigits,_that.institution,_that.countsAsSavings);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Account implements Account {
  const _Account({required this.id, required this.name, required this.type, this.openingBalance = 0, this.balance = 0, this.color, this.sortOrder = 0, this.archivedAt, this.createdAt = 0, this.updatedAt = 0, this.hasTransactions = false, this.card,  List<String> matchDigits = const <String>[], this.institution, this.countsAsSavings = false}): _matchDigits = matchDigits;
  factory _Account.fromJson(Map<String, dynamic> json) => _$AccountFromJson(json);

@override final  String id;
@override final  String name;
@override final  String type;
@override@JsonKey() final  int openingBalance;
@override@JsonKey() final  int balance;
@override final  String? color;
@override@JsonKey() final  int sortOrder;
@override final  int? archivedAt;
@override@JsonKey() final  int createdAt;
@override@JsonKey() final  int updatedAt;
@override@JsonKey() final  bool hasTransactions;
@override final  CardDetails? card;
 final  List<String> _matchDigits;
@override@JsonKey() List<String> get matchDigits {
  if (_matchDigits is EqualUnmodifiableListView) return _matchDigits;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_matchDigits);
}

@override final  String? institution;
@override@JsonKey() final  bool countsAsSavings;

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
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Account&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.type, type) || other.type == type)&&(identical(other.openingBalance, openingBalance) || other.openingBalance == openingBalance)&&(identical(other.balance, balance) || other.balance == balance)&&(identical(other.color, color) || other.color == color)&&(identical(other.sortOrder, sortOrder) || other.sortOrder == sortOrder)&&(identical(other.archivedAt, archivedAt) || other.archivedAt == archivedAt)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.hasTransactions, hasTransactions) || other.hasTransactions == hasTransactions)&&(identical(other.card, card) || other.card == card)&&const DeepCollectionEquality().equals(other.matchDigits, _matchDigits)&&(identical(other.institution, institution) || other.institution == institution)&&(identical(other.countsAsSavings, countsAsSavings) || other.countsAsSavings == countsAsSavings));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,name,type,openingBalance,balance,color,sortOrder,archivedAt,createdAt,updatedAt,hasTransactions,card,const DeepCollectionEquality().hash(_matchDigits),institution,countsAsSavings);
}

@override
String toString() {
    return 'Account(id: $id, name: $name, type: $type, openingBalance: $openingBalance, balance: $balance, color: $color, sortOrder: $sortOrder, archivedAt: $archivedAt, createdAt: $createdAt, updatedAt: $updatedAt, hasTransactions: $hasTransactions, card: $card, matchDigits: $matchDigits, institution: $institution, countsAsSavings: $countsAsSavings)';
}


}

/// @nodoc
abstract mixin class _$AccountCopyWith<$Res> implements $AccountCopyWith<$Res> {
  factory _$AccountCopyWith(_Account value, $Res Function(_Account) _then) = __$AccountCopyWithImpl;
@override @useResult
$Res call({
 String id, String name, String type, int openingBalance, int balance, String? color, int sortOrder, int? archivedAt, int createdAt, int updatedAt, bool hasTransactions, CardDetails? card, List<String> matchDigits, String? institution, bool countsAsSavings
});


@override $CardDetailsCopyWith<$Res>? get card;

}
/// @nodoc
class __$AccountCopyWithImpl<$Res>
    implements _$AccountCopyWith<$Res> {
  __$AccountCopyWithImpl(this._self, this._then);

  final _Account _self;
  final $Res Function(_Account) _then;

/// Create a copy of Account
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? type = null,Object? openingBalance = null,Object? balance = null,Object? color = freezed,Object? sortOrder = null,Object? archivedAt = freezed,Object? createdAt = null,Object? updatedAt = null,Object? hasTransactions = null,Object? card = freezed,Object? matchDigits = null,Object? institution = freezed,Object? countsAsSavings = null,}) {
  return _then(_Account(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,openingBalance: null == openingBalance ? _self.openingBalance : openingBalance // ignore: cast_nullable_to_non_nullable
as int,balance: null == balance ? _self.balance : balance // ignore: cast_nullable_to_non_nullable
as int,color: freezed == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as String?,sortOrder: null == sortOrder ? _self.sortOrder : sortOrder // ignore: cast_nullable_to_non_nullable
as int,archivedAt: freezed == archivedAt ? _self.archivedAt : archivedAt // ignore: cast_nullable_to_non_nullable
as int?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as int,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as int,hasTransactions: null == hasTransactions ? _self.hasTransactions : hasTransactions // ignore: cast_nullable_to_non_nullable
as bool,card: freezed == card ? _self.card : card // ignore: cast_nullable_to_non_nullable
as CardDetails?,matchDigits: null == matchDigits ? _self._matchDigits : matchDigits // ignore: cast_nullable_to_non_nullable
as List<String>,institution: freezed == institution ? _self.institution : institution // ignore: cast_nullable_to_non_nullable
as String?,countsAsSavings: null == countsAsSavings ? _self.countsAsSavings : countsAsSavings // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

/// Create a copy of Account
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$CardDetailsCopyWith<$Res>? get card {
    if (_self.card == null) {
    return null;
  }

  return $CardDetailsCopyWith<$Res>(_self.card!, (value) {
    return _then(_self.copyWith(card: value));
  });
}
}


/// @nodoc
mixin _$Category {

 String get id; String get kind; String get name; String get icon; String get color; int get sortOrder; int? get archivedAt; int get updatedAt; String? get bucket;
/// Create a copy of Category
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$CategoryCopyWith<Category> get copyWith => _$CategoryCopyWithImpl<Category>(this as Category, _$identity);

  /// Serializes this Category to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Category;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Category&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.kind, _this.kind) || other.kind == _this.kind)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.icon, _this.icon) || other.icon == _this.icon)&&(identical(other.color, _this.color) || other.color == _this.color)&&(identical(other.sortOrder, _this.sortOrder) || other.sortOrder == _this.sortOrder)&&(identical(other.archivedAt, _this.archivedAt) || other.archivedAt == _this.archivedAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt)&&(identical(other.bucket, _this.bucket) || other.bucket == _this.bucket));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Category;
  return Object.hash(runtimeType,_this.id,_this.kind,_this.name,_this.icon,_this.color,_this.sortOrder,_this.archivedAt,_this.updatedAt,_this.bucket);
}

@override
String toString() {
  final _this = this as Category;
  return 'Category(id: ${_this.id}, kind: ${_this.kind}, name: ${_this.name}, icon: ${_this.icon}, color: ${_this.color}, sortOrder: ${_this.sortOrder}, archivedAt: ${_this.archivedAt}, updatedAt: ${_this.updatedAt}, bucket: ${_this.bucket})';
}


}

/// @nodoc
abstract mixin class $CategoryCopyWith<$Res>  {
  factory $CategoryCopyWith(Category value, $Res Function(Category) _then) = _$CategoryCopyWithImpl;
@useResult
$Res call({
 String id, String kind, String name, String icon, String color, int sortOrder, int? archivedAt, int updatedAt, String? bucket
});




}
/// @nodoc
class _$CategoryCopyWithImpl<$Res>
    implements $CategoryCopyWith<$Res> {
  _$CategoryCopyWithImpl(this._self, this._then);

  final Category _self;
  final $Res Function(Category) _then;

/// Create a copy of Category
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? kind = null,Object? name = null,Object? icon = null,Object? color = null,Object? sortOrder = null,Object? archivedAt = freezed,Object? updatedAt = null,Object? bucket = freezed,}) {
  return _then(Category(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as String,sortOrder: null == sortOrder ? _self.sortOrder : sortOrder // ignore: cast_nullable_to_non_nullable
as int,archivedAt: freezed == archivedAt ? _self.archivedAt : archivedAt // ignore: cast_nullable_to_non_nullable
as int?,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as int,bucket: freezed == bucket ? _self.bucket : bucket // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [Category].
extension CategoryPatterns on Category {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Category value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Category() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Category value)  $default,){
final _that = this;
switch (_that) {
case _Category():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Category value)?  $default,){
final _that = this;
switch (_that) {
case _Category() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String kind,  String name,  String icon,  String color,  int sortOrder,  int? archivedAt,  int updatedAt,  String? bucket)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Category() when $default != null:
return $default(_that.id,_that.kind,_that.name,_that.icon,_that.color,_that.sortOrder,_that.archivedAt,_that.updatedAt,_that.bucket);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String kind,  String name,  String icon,  String color,  int sortOrder,  int? archivedAt,  int updatedAt,  String? bucket)  $default,) {final _that = this;
switch (_that) {
case _Category():
return $default(_that.id,_that.kind,_that.name,_that.icon,_that.color,_that.sortOrder,_that.archivedAt,_that.updatedAt,_that.bucket);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String kind,  String name,  String icon,  String color,  int sortOrder,  int? archivedAt,  int updatedAt,  String? bucket)?  $default,) {final _that = this;
switch (_that) {
case _Category() when $default != null:
return $default(_that.id,_that.kind,_that.name,_that.icon,_that.color,_that.sortOrder,_that.archivedAt,_that.updatedAt,_that.bucket);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Category implements Category {
  const _Category({required this.id, required this.kind, required this.name, this.icon = 'tag', this.color = 'graphite', this.sortOrder = 0, this.archivedAt, this.updatedAt = 0, this.bucket});
  factory _Category.fromJson(Map<String, dynamic> json) => _$CategoryFromJson(json);

@override final  String id;
@override final  String kind;
@override final  String name;
@override@JsonKey() final  String icon;
@override@JsonKey() final  String color;
@override@JsonKey() final  int sortOrder;
@override final  int? archivedAt;
@override@JsonKey() final  int updatedAt;
@override final  String? bucket;

/// Create a copy of Category
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$CategoryCopyWith<_Category> get copyWith => __$CategoryCopyWithImpl<_Category>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$CategoryToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Category&&(identical(other.id, id) || other.id == id)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.name, name) || other.name == name)&&(identical(other.icon, icon) || other.icon == icon)&&(identical(other.color, color) || other.color == color)&&(identical(other.sortOrder, sortOrder) || other.sortOrder == sortOrder)&&(identical(other.archivedAt, archivedAt) || other.archivedAt == archivedAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.bucket, bucket) || other.bucket == bucket));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,kind,name,icon,color,sortOrder,archivedAt,updatedAt,bucket);
}

@override
String toString() {
    return 'Category(id: $id, kind: $kind, name: $name, icon: $icon, color: $color, sortOrder: $sortOrder, archivedAt: $archivedAt, updatedAt: $updatedAt, bucket: $bucket)';
}


}

/// @nodoc
abstract mixin class _$CategoryCopyWith<$Res> implements $CategoryCopyWith<$Res> {
  factory _$CategoryCopyWith(_Category value, $Res Function(_Category) _then) = __$CategoryCopyWithImpl;
@override @useResult
$Res call({
 String id, String kind, String name, String icon, String color, int sortOrder, int? archivedAt, int updatedAt, String? bucket
});




}
/// @nodoc
class __$CategoryCopyWithImpl<$Res>
    implements _$CategoryCopyWith<$Res> {
  __$CategoryCopyWithImpl(this._self, this._then);

  final _Category _self;
  final $Res Function(_Category) _then;

/// Create a copy of Category
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? kind = null,Object? name = null,Object? icon = null,Object? color = null,Object? sortOrder = null,Object? archivedAt = freezed,Object? updatedAt = null,Object? bucket = freezed,}) {
  return _then(_Category(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,icon: null == icon ? _self.icon : icon // ignore: cast_nullable_to_non_nullable
as String,color: null == color ? _self.color : color // ignore: cast_nullable_to_non_nullable
as String,sortOrder: null == sortOrder ? _self.sortOrder : sortOrder // ignore: cast_nullable_to_non_nullable
as int,archivedAt: freezed == archivedAt ? _self.archivedAt : archivedAt // ignore: cast_nullable_to_non_nullable
as int?,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as int,bucket: freezed == bucket ? _self.bucket : bucket // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$Settings {

 String get baseCurrency; String get timezone; int get weekStartsOn; bool get currencyLocked; int? get dailyLimit; int? get weeklyLimit; int? get monthlyIncome; SplitPercent? get split; int? get updatedAt;
/// Create a copy of Settings
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SettingsCopyWith<Settings> get copyWith => _$SettingsCopyWithImpl<Settings>(this as Settings, _$identity);

  /// Serializes this Settings to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as Settings;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Settings&&(identical(other.baseCurrency, _this.baseCurrency) || other.baseCurrency == _this.baseCurrency)&&(identical(other.timezone, _this.timezone) || other.timezone == _this.timezone)&&(identical(other.weekStartsOn, _this.weekStartsOn) || other.weekStartsOn == _this.weekStartsOn)&&(identical(other.currencyLocked, _this.currencyLocked) || other.currencyLocked == _this.currencyLocked)&&(identical(other.dailyLimit, _this.dailyLimit) || other.dailyLimit == _this.dailyLimit)&&(identical(other.weeklyLimit, _this.weeklyLimit) || other.weeklyLimit == _this.weeklyLimit)&&(identical(other.monthlyIncome, _this.monthlyIncome) || other.monthlyIncome == _this.monthlyIncome)&&(identical(other.split, _this.split) || other.split == _this.split)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as Settings;
  return Object.hash(runtimeType,_this.baseCurrency,_this.timezone,_this.weekStartsOn,_this.currencyLocked,_this.dailyLimit,_this.weeklyLimit,_this.monthlyIncome,_this.split,_this.updatedAt);
}

@override
String toString() {
  final _this = this as Settings;
  return 'Settings(baseCurrency: ${_this.baseCurrency}, timezone: ${_this.timezone}, weekStartsOn: ${_this.weekStartsOn}, currencyLocked: ${_this.currencyLocked}, dailyLimit: ${_this.dailyLimit}, weeklyLimit: ${_this.weeklyLimit}, monthlyIncome: ${_this.monthlyIncome}, split: ${_this.split}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $SettingsCopyWith<$Res>  {
  factory $SettingsCopyWith(Settings value, $Res Function(Settings) _then) = _$SettingsCopyWithImpl;
@useResult
$Res call({
 String baseCurrency, String timezone, int weekStartsOn, bool currencyLocked, int? dailyLimit, int? weeklyLimit, int? monthlyIncome, SplitPercent? split, int? updatedAt
});


$SplitPercentCopyWith<$Res>? get split;

}
/// @nodoc
class _$SettingsCopyWithImpl<$Res>
    implements $SettingsCopyWith<$Res> {
  _$SettingsCopyWithImpl(this._self, this._then);

  final Settings _self;
  final $Res Function(Settings) _then;

/// Create a copy of Settings
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? baseCurrency = null,Object? timezone = null,Object? weekStartsOn = null,Object? currencyLocked = null,Object? dailyLimit = freezed,Object? weeklyLimit = freezed,Object? monthlyIncome = freezed,Object? split = freezed,Object? updatedAt = freezed,}) {
  return _then(Settings(
baseCurrency: null == baseCurrency ? _self.baseCurrency : baseCurrency // ignore: cast_nullable_to_non_nullable
as String,timezone: null == timezone ? _self.timezone : timezone // ignore: cast_nullable_to_non_nullable
as String,weekStartsOn: null == weekStartsOn ? _self.weekStartsOn : weekStartsOn // ignore: cast_nullable_to_non_nullable
as int,currencyLocked: null == currencyLocked ? _self.currencyLocked : currencyLocked // ignore: cast_nullable_to_non_nullable
as bool,dailyLimit: freezed == dailyLimit ? _self.dailyLimit : dailyLimit // ignore: cast_nullable_to_non_nullable
as int?,weeklyLimit: freezed == weeklyLimit ? _self.weeklyLimit : weeklyLimit // ignore: cast_nullable_to_non_nullable
as int?,monthlyIncome: freezed == monthlyIncome ? _self.monthlyIncome : monthlyIncome // ignore: cast_nullable_to_non_nullable
as int?,split: freezed == split ? _self.split : split // ignore: cast_nullable_to_non_nullable
as SplitPercent?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}
/// Create a copy of Settings
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SplitPercentCopyWith<$Res>? get split {
    if (_self.split == null) {
    return null;
  }

  return $SplitPercentCopyWith<$Res>(_self.split!, (value) {
    return _then(_self.copyWith(split: value));
  });
}
}


/// Adds pattern-matching-related methods to [Settings].
extension SettingsPatterns on Settings {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Settings value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Settings() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Settings value)  $default,){
final _that = this;
switch (_that) {
case _Settings():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Settings value)?  $default,){
final _that = this;
switch (_that) {
case _Settings() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String baseCurrency,  String timezone,  int weekStartsOn,  bool currencyLocked,  int? dailyLimit,  int? weeklyLimit,  int? monthlyIncome,  SplitPercent? split,  int? updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Settings() when $default != null:
return $default(_that.baseCurrency,_that.timezone,_that.weekStartsOn,_that.currencyLocked,_that.dailyLimit,_that.weeklyLimit,_that.monthlyIncome,_that.split,_that.updatedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String baseCurrency,  String timezone,  int weekStartsOn,  bool currencyLocked,  int? dailyLimit,  int? weeklyLimit,  int? monthlyIncome,  SplitPercent? split,  int? updatedAt)  $default,) {final _that = this;
switch (_that) {
case _Settings():
return $default(_that.baseCurrency,_that.timezone,_that.weekStartsOn,_that.currencyLocked,_that.dailyLimit,_that.weeklyLimit,_that.monthlyIncome,_that.split,_that.updatedAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String baseCurrency,  String timezone,  int weekStartsOn,  bool currencyLocked,  int? dailyLimit,  int? weeklyLimit,  int? monthlyIncome,  SplitPercent? split,  int? updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _Settings() when $default != null:
return $default(_that.baseCurrency,_that.timezone,_that.weekStartsOn,_that.currencyLocked,_that.dailyLimit,_that.weeklyLimit,_that.monthlyIncome,_that.split,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Settings implements Settings {
  const _Settings({this.baseCurrency = 'INR', this.timezone = 'Asia/Kolkata', this.weekStartsOn = 1, this.currencyLocked = false, this.dailyLimit, this.weeklyLimit, this.monthlyIncome, this.split, this.updatedAt});
  factory _Settings.fromJson(Map<String, dynamic> json) => _$SettingsFromJson(json);

@override@JsonKey() final  String baseCurrency;
@override@JsonKey() final  String timezone;
@override@JsonKey() final  int weekStartsOn;
@override@JsonKey() final  bool currencyLocked;
@override final  int? dailyLimit;
@override final  int? weeklyLimit;
@override final  int? monthlyIncome;
@override final  SplitPercent? split;
@override final  int? updatedAt;

/// Create a copy of Settings
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SettingsCopyWith<_Settings> get copyWith => __$SettingsCopyWithImpl<_Settings>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SettingsToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _Settings&&(identical(other.baseCurrency, baseCurrency) || other.baseCurrency == baseCurrency)&&(identical(other.timezone, timezone) || other.timezone == timezone)&&(identical(other.weekStartsOn, weekStartsOn) || other.weekStartsOn == weekStartsOn)&&(identical(other.currencyLocked, currencyLocked) || other.currencyLocked == currencyLocked)&&(identical(other.dailyLimit, dailyLimit) || other.dailyLimit == dailyLimit)&&(identical(other.weeklyLimit, weeklyLimit) || other.weeklyLimit == weeklyLimit)&&(identical(other.monthlyIncome, monthlyIncome) || other.monthlyIncome == monthlyIncome)&&(identical(other.split, split) || other.split == split)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,baseCurrency,timezone,weekStartsOn,currencyLocked,dailyLimit,weeklyLimit,monthlyIncome,split,updatedAt);
}

@override
String toString() {
    return 'Settings(baseCurrency: $baseCurrency, timezone: $timezone, weekStartsOn: $weekStartsOn, currencyLocked: $currencyLocked, dailyLimit: $dailyLimit, weeklyLimit: $weeklyLimit, monthlyIncome: $monthlyIncome, split: $split, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$SettingsCopyWith<$Res> implements $SettingsCopyWith<$Res> {
  factory _$SettingsCopyWith(_Settings value, $Res Function(_Settings) _then) = __$SettingsCopyWithImpl;
@override @useResult
$Res call({
 String baseCurrency, String timezone, int weekStartsOn, bool currencyLocked, int? dailyLimit, int? weeklyLimit, int? monthlyIncome, SplitPercent? split, int? updatedAt
});


@override $SplitPercentCopyWith<$Res>? get split;

}
/// @nodoc
class __$SettingsCopyWithImpl<$Res>
    implements _$SettingsCopyWith<$Res> {
  __$SettingsCopyWithImpl(this._self, this._then);

  final _Settings _self;
  final $Res Function(_Settings) _then;

/// Create a copy of Settings
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? baseCurrency = null,Object? timezone = null,Object? weekStartsOn = null,Object? currencyLocked = null,Object? dailyLimit = freezed,Object? weeklyLimit = freezed,Object? monthlyIncome = freezed,Object? split = freezed,Object? updatedAt = freezed,}) {
  return _then(_Settings(
baseCurrency: null == baseCurrency ? _self.baseCurrency : baseCurrency // ignore: cast_nullable_to_non_nullable
as String,timezone: null == timezone ? _self.timezone : timezone // ignore: cast_nullable_to_non_nullable
as String,weekStartsOn: null == weekStartsOn ? _self.weekStartsOn : weekStartsOn // ignore: cast_nullable_to_non_nullable
as int,currencyLocked: null == currencyLocked ? _self.currencyLocked : currencyLocked // ignore: cast_nullable_to_non_nullable
as bool,dailyLimit: freezed == dailyLimit ? _self.dailyLimit : dailyLimit // ignore: cast_nullable_to_non_nullable
as int?,weeklyLimit: freezed == weeklyLimit ? _self.weeklyLimit : weeklyLimit // ignore: cast_nullable_to_non_nullable
as int?,monthlyIncome: freezed == monthlyIncome ? _self.monthlyIncome : monthlyIncome // ignore: cast_nullable_to_non_nullable
as int?,split: freezed == split ? _self.split : split // ignore: cast_nullable_to_non_nullable
as SplitPercent?,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as int?,
  ));
}

/// Create a copy of Settings
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$SplitPercentCopyWith<$Res>? get split {
    if (_self.split == null) {
    return null;
  }

  return $SplitPercentCopyWith<$Res>(_self.split!, (value) {
    return _then(_self.copyWith(split: value));
  });
}
}


/// @nodoc
mixin _$SplitPercent {

 int get needs; int get wants; int get savings;
/// Create a copy of SplitPercent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$SplitPercentCopyWith<SplitPercent> get copyWith => _$SplitPercentCopyWithImpl<SplitPercent>(this as SplitPercent, _$identity);

  /// Serializes this SplitPercent to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  final _this = this as SplitPercent;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is SplitPercent&&(identical(other.needs, _this.needs) || other.needs == _this.needs)&&(identical(other.wants, _this.wants) || other.wants == _this.wants)&&(identical(other.savings, _this.savings) || other.savings == _this.savings));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as SplitPercent;
  return Object.hash(runtimeType,_this.needs,_this.wants,_this.savings);
}

@override
String toString() {
  final _this = this as SplitPercent;
  return 'SplitPercent(needs: ${_this.needs}, wants: ${_this.wants}, savings: ${_this.savings})';
}


}

/// @nodoc
abstract mixin class $SplitPercentCopyWith<$Res>  {
  factory $SplitPercentCopyWith(SplitPercent value, $Res Function(SplitPercent) _then) = _$SplitPercentCopyWithImpl;
@useResult
$Res call({
 int needs, int wants, int savings
});




}
/// @nodoc
class _$SplitPercentCopyWithImpl<$Res>
    implements $SplitPercentCopyWith<$Res> {
  _$SplitPercentCopyWithImpl(this._self, this._then);

  final SplitPercent _self;
  final $Res Function(SplitPercent) _then;

/// Create a copy of SplitPercent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? needs = null,Object? wants = null,Object? savings = null,}) {
  return _then(SplitPercent(
needs: null == needs ? _self.needs : needs // ignore: cast_nullable_to_non_nullable
as int,wants: null == wants ? _self.wants : wants // ignore: cast_nullable_to_non_nullable
as int,savings: null == savings ? _self.savings : savings // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [SplitPercent].
extension SplitPercentPatterns on SplitPercent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _SplitPercent value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _SplitPercent() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _SplitPercent value)  $default,){
final _that = this;
switch (_that) {
case _SplitPercent():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _SplitPercent value)?  $default,){
final _that = this;
switch (_that) {
case _SplitPercent() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( int needs,  int wants,  int savings)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _SplitPercent() when $default != null:
return $default(_that.needs,_that.wants,_that.savings);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( int needs,  int wants,  int savings)  $default,) {final _that = this;
switch (_that) {
case _SplitPercent():
return $default(_that.needs,_that.wants,_that.savings);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( int needs,  int wants,  int savings)?  $default,) {final _that = this;
switch (_that) {
case _SplitPercent() when $default != null:
return $default(_that.needs,_that.wants,_that.savings);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _SplitPercent implements SplitPercent {
  const _SplitPercent({this.needs = 0, this.wants = 0, this.savings = 0});
  factory _SplitPercent.fromJson(Map<String, dynamic> json) => _$SplitPercentFromJson(json);

@override@JsonKey() final  int needs;
@override@JsonKey() final  int wants;
@override@JsonKey() final  int savings;

/// Create a copy of SplitPercent
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$SplitPercentCopyWith<_SplitPercent> get copyWith => __$SplitPercentCopyWithImpl<_SplitPercent>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$SplitPercentToJson(this, );
}

@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _SplitPercent&&(identical(other.needs, needs) || other.needs == needs)&&(identical(other.wants, wants) || other.wants == wants)&&(identical(other.savings, savings) || other.savings == savings));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,needs,wants,savings);
}

@override
String toString() {
    return 'SplitPercent(needs: $needs, wants: $wants, savings: $savings)';
}


}

/// @nodoc
abstract mixin class _$SplitPercentCopyWith<$Res> implements $SplitPercentCopyWith<$Res> {
  factory _$SplitPercentCopyWith(_SplitPercent value, $Res Function(_SplitPercent) _then) = __$SplitPercentCopyWithImpl;
@override @useResult
$Res call({
 int needs, int wants, int savings
});




}
/// @nodoc
class __$SplitPercentCopyWithImpl<$Res>
    implements _$SplitPercentCopyWith<$Res> {
  __$SplitPercentCopyWithImpl(this._self, this._then);

  final _SplitPercent _self;
  final $Res Function(_SplitPercent) _then;

/// Create a copy of SplitPercent
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? needs = null,Object? wants = null,Object? savings = null,}) {
  return _then(_SplitPercent(
needs: null == needs ? _self.needs : needs // ignore: cast_nullable_to_non_nullable
as int,wants: null == wants ? _self.wants : wants // ignore: cast_nullable_to_non_nullable
as int,savings: null == savings ? _self.savings : savings // ignore: cast_nullable_to_non_nullable
as int,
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

 String get id; String get type; int get amount; String get accountId; String? get toAccountId; String? get categoryId; int get occurredAt; String get localDate; String? get payee; String? get note; String get source; String? get reviewStatus; int get createdAt; int get updatedAt;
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
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LedgerTransaction&&(identical(other.id, _this.id) || other.id == _this.id)&&(identical(other.type, _this.type) || other.type == _this.type)&&(identical(other.amount, _this.amount) || other.amount == _this.amount)&&(identical(other.accountId, _this.accountId) || other.accountId == _this.accountId)&&(identical(other.toAccountId, _this.toAccountId) || other.toAccountId == _this.toAccountId)&&(identical(other.categoryId, _this.categoryId) || other.categoryId == _this.categoryId)&&(identical(other.occurredAt, _this.occurredAt) || other.occurredAt == _this.occurredAt)&&(identical(other.localDate, _this.localDate) || other.localDate == _this.localDate)&&(identical(other.payee, _this.payee) || other.payee == _this.payee)&&(identical(other.note, _this.note) || other.note == _this.note)&&(identical(other.source, _this.source) || other.source == _this.source)&&(identical(other.reviewStatus, _this.reviewStatus) || other.reviewStatus == _this.reviewStatus)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt)&&(identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as LedgerTransaction;
  return Object.hash(runtimeType,_this.id,_this.type,_this.amount,_this.accountId,_this.toAccountId,_this.categoryId,_this.occurredAt,_this.localDate,_this.payee,_this.note,_this.source,_this.reviewStatus,_this.createdAt,_this.updatedAt);
}

@override
String toString() {
  final _this = this as LedgerTransaction;
  return 'LedgerTransaction(id: ${_this.id}, type: ${_this.type}, amount: ${_this.amount}, accountId: ${_this.accountId}, toAccountId: ${_this.toAccountId}, categoryId: ${_this.categoryId}, occurredAt: ${_this.occurredAt}, localDate: ${_this.localDate}, payee: ${_this.payee}, note: ${_this.note}, source: ${_this.source}, reviewStatus: ${_this.reviewStatus}, createdAt: ${_this.createdAt}, updatedAt: ${_this.updatedAt})';
}


}

/// @nodoc
abstract mixin class $LedgerTransactionCopyWith<$Res>  {
  factory $LedgerTransactionCopyWith(LedgerTransaction value, $Res Function(LedgerTransaction) _then) = _$LedgerTransactionCopyWithImpl;
@useResult
$Res call({
 String id, String type, int amount, String accountId, String? toAccountId, String? categoryId, int occurredAt, String localDate, String? payee, String? note, String source, String? reviewStatus, int createdAt, int updatedAt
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
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? type = null,Object? amount = null,Object? accountId = null,Object? toAccountId = freezed,Object? categoryId = freezed,Object? occurredAt = null,Object? localDate = null,Object? payee = freezed,Object? note = freezed,Object? source = null,Object? reviewStatus = freezed,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(LedgerTransaction(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int,accountId: null == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String,toAccountId: freezed == toAccountId ? _self.toAccountId : toAccountId // ignore: cast_nullable_to_non_nullable
as String?,categoryId: freezed == categoryId ? _self.categoryId : categoryId // ignore: cast_nullable_to_non_nullable
as String?,occurredAt: null == occurredAt ? _self.occurredAt : occurredAt // ignore: cast_nullable_to_non_nullable
as int,localDate: null == localDate ? _self.localDate : localDate // ignore: cast_nullable_to_non_nullable
as String,payee: freezed == payee ? _self.payee : payee // ignore: cast_nullable_to_non_nullable
as String?,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,reviewStatus: freezed == reviewStatus ? _self.reviewStatus : reviewStatus // ignore: cast_nullable_to_non_nullable
as String?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as int,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as int,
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String id,  String type,  int amount,  String accountId,  String? toAccountId,  String? categoryId,  int occurredAt,  String localDate,  String? payee,  String? note,  String source,  String? reviewStatus,  int createdAt,  int updatedAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _LedgerTransaction() when $default != null:
return $default(_that.id,_that.type,_that.amount,_that.accountId,_that.toAccountId,_that.categoryId,_that.occurredAt,_that.localDate,_that.payee,_that.note,_that.source,_that.reviewStatus,_that.createdAt,_that.updatedAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String id,  String type,  int amount,  String accountId,  String? toAccountId,  String? categoryId,  int occurredAt,  String localDate,  String? payee,  String? note,  String source,  String? reviewStatus,  int createdAt,  int updatedAt)  $default,) {final _that = this;
switch (_that) {
case _LedgerTransaction():
return $default(_that.id,_that.type,_that.amount,_that.accountId,_that.toAccountId,_that.categoryId,_that.occurredAt,_that.localDate,_that.payee,_that.note,_that.source,_that.reviewStatus,_that.createdAt,_that.updatedAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String id,  String type,  int amount,  String accountId,  String? toAccountId,  String? categoryId,  int occurredAt,  String localDate,  String? payee,  String? note,  String source,  String? reviewStatus,  int createdAt,  int updatedAt)?  $default,) {final _that = this;
switch (_that) {
case _LedgerTransaction() when $default != null:
return $default(_that.id,_that.type,_that.amount,_that.accountId,_that.toAccountId,_that.categoryId,_that.occurredAt,_that.localDate,_that.payee,_that.note,_that.source,_that.reviewStatus,_that.createdAt,_that.updatedAt);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _LedgerTransaction implements LedgerTransaction {
  const _LedgerTransaction({required this.id, required this.type, required this.amount, required this.accountId, this.toAccountId, this.categoryId, required this.occurredAt, required this.localDate, this.payee, this.note, this.source = 'manual', this.reviewStatus, this.createdAt = 0, this.updatedAt = 0});
  factory _LedgerTransaction.fromJson(Map<String, dynamic> json) => _$LedgerTransactionFromJson(json);

@override final  String id;
@override final  String type;
@override final  int amount;
@override final  String accountId;
@override final  String? toAccountId;
@override final  String? categoryId;
@override final  int occurredAt;
@override final  String localDate;
@override final  String? payee;
@override final  String? note;
@override@JsonKey() final  String source;
@override final  String? reviewStatus;
@override@JsonKey() final  int createdAt;
@override@JsonKey() final  int updatedAt;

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
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _LedgerTransaction&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.accountId, accountId) || other.accountId == accountId)&&(identical(other.toAccountId, toAccountId) || other.toAccountId == toAccountId)&&(identical(other.categoryId, categoryId) || other.categoryId == categoryId)&&(identical(other.occurredAt, occurredAt) || other.occurredAt == occurredAt)&&(identical(other.localDate, localDate) || other.localDate == localDate)&&(identical(other.payee, payee) || other.payee == payee)&&(identical(other.note, note) || other.note == note)&&(identical(other.source, source) || other.source == source)&&(identical(other.reviewStatus, reviewStatus) || other.reviewStatus == reviewStatus)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,id,type,amount,accountId,toAccountId,categoryId,occurredAt,localDate,payee,note,source,reviewStatus,createdAt,updatedAt);
}

@override
String toString() {
    return 'LedgerTransaction(id: $id, type: $type, amount: $amount, accountId: $accountId, toAccountId: $toAccountId, categoryId: $categoryId, occurredAt: $occurredAt, localDate: $localDate, payee: $payee, note: $note, source: $source, reviewStatus: $reviewStatus, createdAt: $createdAt, updatedAt: $updatedAt)';
}


}

/// @nodoc
abstract mixin class _$LedgerTransactionCopyWith<$Res> implements $LedgerTransactionCopyWith<$Res> {
  factory _$LedgerTransactionCopyWith(_LedgerTransaction value, $Res Function(_LedgerTransaction) _then) = __$LedgerTransactionCopyWithImpl;
@override @useResult
$Res call({
 String id, String type, int amount, String accountId, String? toAccountId, String? categoryId, int occurredAt, String localDate, String? payee, String? note, String source, String? reviewStatus, int createdAt, int updatedAt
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
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? type = null,Object? amount = null,Object? accountId = null,Object? toAccountId = freezed,Object? categoryId = freezed,Object? occurredAt = null,Object? localDate = null,Object? payee = freezed,Object? note = freezed,Object? source = null,Object? reviewStatus = freezed,Object? createdAt = null,Object? updatedAt = null,}) {
  return _then(_LedgerTransaction(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as String,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as int,accountId: null == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String,toAccountId: freezed == toAccountId ? _self.toAccountId : toAccountId // ignore: cast_nullable_to_non_nullable
as String?,categoryId: freezed == categoryId ? _self.categoryId : categoryId // ignore: cast_nullable_to_non_nullable
as String?,occurredAt: null == occurredAt ? _self.occurredAt : occurredAt // ignore: cast_nullable_to_non_nullable
as int,localDate: null == localDate ? _self.localDate : localDate // ignore: cast_nullable_to_non_nullable
as String,payee: freezed == payee ? _self.payee : payee // ignore: cast_nullable_to_non_nullable
as String?,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,source: null == source ? _self.source : source // ignore: cast_nullable_to_non_nullable
as String,reviewStatus: freezed == reviewStatus ? _self.reviewStatus : reviewStatus // ignore: cast_nullable_to_non_nullable
as String?,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as int,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$TransactionPage {

 List<LedgerTransaction> get items; String? get nextCursor;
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
  return identical(this, other) || (other.runtimeType == runtimeType&&other is TransactionPage&&const DeepCollectionEquality().equals(other.items, _this.items)&&(identical(other.nextCursor, _this.nextCursor) || other.nextCursor == _this.nextCursor));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
  final _this = this as TransactionPage;
  return Object.hash(runtimeType,const DeepCollectionEquality().hash(_this.items),_this.nextCursor);
}

@override
String toString() {
  final _this = this as TransactionPage;
  return 'TransactionPage(items: ${_this.items}, nextCursor: ${_this.nextCursor})';
}


}

/// @nodoc
abstract mixin class $TransactionPageCopyWith<$Res>  {
  factory $TransactionPageCopyWith(TransactionPage value, $Res Function(TransactionPage) _then) = _$TransactionPageCopyWithImpl;
@useResult
$Res call({
 List<LedgerTransaction> items, String? nextCursor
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
@pragma('vm:prefer-inline') @override $Res call({Object? items = null,Object? nextCursor = freezed,}) {
  return _then(TransactionPage(
items: null == items ? _self.items : items // ignore: cast_nullable_to_non_nullable
as List<LedgerTransaction>,nextCursor: freezed == nextCursor ? _self.nextCursor : nextCursor // ignore: cast_nullable_to_non_nullable
as String?,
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( List<LedgerTransaction> items,  String? nextCursor)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _TransactionPage() when $default != null:
return $default(_that.items,_that.nextCursor);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( List<LedgerTransaction> items,  String? nextCursor)  $default,) {final _that = this;
switch (_that) {
case _TransactionPage():
return $default(_that.items,_that.nextCursor);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( List<LedgerTransaction> items,  String? nextCursor)?  $default,) {final _that = this;
switch (_that) {
case _TransactionPage() when $default != null:
return $default(_that.items,_that.nextCursor);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _TransactionPage implements TransactionPage {
  const _TransactionPage({ List<LedgerTransaction> items = const <LedgerTransaction>[], this.nextCursor}): _items = items;
  factory _TransactionPage.fromJson(Map<String, dynamic> json) => _$TransactionPageFromJson(json);

 final  List<LedgerTransaction> _items;
@override@JsonKey() List<LedgerTransaction> get items {
  if (_items is EqualUnmodifiableListView) return _items;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_items);
}

@override final  String? nextCursor;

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
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _TransactionPage&&const DeepCollectionEquality().equals(other.items, _items)&&(identical(other.nextCursor, nextCursor) || other.nextCursor == nextCursor));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode {
    return Object.hash(runtimeType,const DeepCollectionEquality().hash(_items),nextCursor);
}

@override
String toString() {
    return 'TransactionPage(items: $items, nextCursor: $nextCursor)';
}


}

/// @nodoc
abstract mixin class _$TransactionPageCopyWith<$Res> implements $TransactionPageCopyWith<$Res> {
  factory _$TransactionPageCopyWith(_TransactionPage value, $Res Function(_TransactionPage) _then) = __$TransactionPageCopyWithImpl;
@override @useResult
$Res call({
 List<LedgerTransaction> items, String? nextCursor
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
@override @pragma('vm:prefer-inline') $Res call({Object? items = null,Object? nextCursor = freezed,}) {
  return _then(_TransactionPage(
items: null == items ? _self._items : items // ignore: cast_nullable_to_non_nullable
as List<LedgerTransaction>,nextCursor: freezed == nextCursor ? _self.nextCursor : nextCursor // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
