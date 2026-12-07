// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'musician_profile_entity.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$MusicianProfileEntity {

 String get profileId; String get role; String get name; DateTime get createdAt;
/// Create a copy of MusicianProfileEntity
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$MusicianProfileEntityCopyWith<MusicianProfileEntity> get copyWith => _$MusicianProfileEntityCopyWithImpl<MusicianProfileEntity>(this as MusicianProfileEntity, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as MusicianProfileEntity;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is MusicianProfileEntity&&(identical(other.profileId, _this.profileId) || other.profileId == _this.profileId)&&(identical(other.role, _this.role) || other.role == _this.role)&&(identical(other.name, _this.name) || other.name == _this.name)&&(identical(other.createdAt, _this.createdAt) || other.createdAt == _this.createdAt));
}


@override
int get hashCode {
  final _this = this as MusicianProfileEntity;
  return Object.hash(runtimeType,_this.profileId,_this.role,_this.name,_this.createdAt);
}

@override
String toString() {
  final _this = this as MusicianProfileEntity;
  return 'MusicianProfileEntity(profileId: ${_this.profileId}, role: ${_this.role}, name: ${_this.name}, createdAt: ${_this.createdAt})';
}


}

/// @nodoc
abstract mixin class $MusicianProfileEntityCopyWith<$Res>  {
  factory $MusicianProfileEntityCopyWith(MusicianProfileEntity value, $Res Function(MusicianProfileEntity) _then) = _$MusicianProfileEntityCopyWithImpl;
@useResult
$Res call({
 String profileId, String role, String name, DateTime createdAt
});




}
/// @nodoc
class _$MusicianProfileEntityCopyWithImpl<$Res>
    implements $MusicianProfileEntityCopyWith<$Res> {
  _$MusicianProfileEntityCopyWithImpl(this._self, this._then);

  final MusicianProfileEntity _self;
  final $Res Function(MusicianProfileEntity) _then;

/// Create a copy of MusicianProfileEntity
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? profileId = null,Object? role = null,Object? name = null,Object? createdAt = null,}) {
  return _then(MusicianProfileEntity(
profileId: null == profileId ? _self.profileId : profileId // ignore: cast_nullable_to_non_nullable
as String,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}

}


/// Adds pattern-matching-related methods to [MusicianProfileEntity].
extension MusicianProfileEntityPatterns on MusicianProfileEntity {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _MusicianProfileEntity value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _MusicianProfileEntity() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _MusicianProfileEntity value)  $default,){
final _that = this;
switch (_that) {
case _MusicianProfileEntity():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _MusicianProfileEntity value)?  $default,){
final _that = this;
switch (_that) {
case _MusicianProfileEntity() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String profileId,  String role,  String name,  DateTime createdAt)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _MusicianProfileEntity() when $default != null:
return $default(_that.profileId,_that.role,_that.name,_that.createdAt);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String profileId,  String role,  String name,  DateTime createdAt)  $default,) {final _that = this;
switch (_that) {
case _MusicianProfileEntity():
return $default(_that.profileId,_that.role,_that.name,_that.createdAt);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String profileId,  String role,  String name,  DateTime createdAt)?  $default,) {final _that = this;
switch (_that) {
case _MusicianProfileEntity() when $default != null:
return $default(_that.profileId,_that.role,_that.name,_that.createdAt);case _:
  return null;

}
}

}

/// @nodoc


class _MusicianProfileEntity extends MusicianProfileEntity {
  const _MusicianProfileEntity({required this.profileId, required this.role, required this.name, required this.createdAt}): super._();
  

@override final  String profileId;
@override final  String role;
@override final  String name;
@override final  DateTime createdAt;

/// Create a copy of MusicianProfileEntity
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$MusicianProfileEntityCopyWith<_MusicianProfileEntity> get copyWith => __$MusicianProfileEntityCopyWithImpl<_MusicianProfileEntity>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _MusicianProfileEntity&&(identical(other.profileId, profileId) || other.profileId == profileId)&&(identical(other.role, role) || other.role == role)&&(identical(other.name, name) || other.name == name)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt));
}


@override
int get hashCode {
    return Object.hash(runtimeType,profileId,role,name,createdAt);
}

@override
String toString() {
    return 'MusicianProfileEntity(profileId: $profileId, role: $role, name: $name, createdAt: $createdAt)';
}


}

/// @nodoc
abstract mixin class _$MusicianProfileEntityCopyWith<$Res> implements $MusicianProfileEntityCopyWith<$Res> {
  factory _$MusicianProfileEntityCopyWith(_MusicianProfileEntity value, $Res Function(_MusicianProfileEntity) _then) = __$MusicianProfileEntityCopyWithImpl;
@override @useResult
$Res call({
 String profileId, String role, String name, DateTime createdAt
});




}
/// @nodoc
class __$MusicianProfileEntityCopyWithImpl<$Res>
    implements _$MusicianProfileEntityCopyWith<$Res> {
  __$MusicianProfileEntityCopyWithImpl(this._self, this._then);

  final _MusicianProfileEntity _self;
  final $Res Function(_MusicianProfileEntity) _then;

/// Create a copy of MusicianProfileEntity
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? profileId = null,Object? role = null,Object? name = null,Object? createdAt = null,}) {
  return _then(_MusicianProfileEntity(
profileId: null == profileId ? _self.profileId : profileId // ignore: cast_nullable_to_non_nullable
as String,role: null == role ? _self.role : role // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,
  ));
}


}

// dart format on
