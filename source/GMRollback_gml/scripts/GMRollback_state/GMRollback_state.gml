// GMRollback: helpers that put the game's state into a buffer and take it out again.
//
// From fast to comfortable:
//   1. buffer_write / buffer_read by hand: the fastest.
//   2. rollnet_write_fields / rollnet_read_fields: a list of fields of a struct or an instance, all numbers.
//   3. rollnet_write_value / rollnet_read_value: any value, with structs and arrays inside each other. The sync test can then say
//      the name of the field that went wrong.
//   4. A world (rollnet_world_...): instances that are made and destroyed during the match.

// ---------------------------------------------------------------------------------------------------------------- fields

/// Prepares a list of fields for rollnet_write_fields. Make it once.
/// @param {array<string>} names
function rollnet_fields(_names)
{
	var _n = array_length(_names), _hashes = array_create(_n, 0);
	for (var _i = 0; _i < _n; _i++) _hashes[_i] = variable_get_hash(_names[_i]);
	return { names: _names, hashes: _hashes, size: _n };
}

/// Writes these fields (numbers) of a struct or an instance
function rollnet_write_fields(_buffer, _target, _fields)
{
	var _n = _fields.size;
	if (is_struct(_target))
	{
		var _h = _fields.hashes;
		for (var _i = 0; _i < _n; _i++) buffer_write(_buffer, buffer_f64, struct_get_from_hash(_target, _h[_i]));
	}
	else
	{
		var _k = _fields.names;
		for (var _i = 0; _i < _n; _i++) buffer_write(_buffer, buffer_f64, variable_instance_get(_target, _k[_i]));
	}
}

function rollnet_read_fields(_buffer, _target, _fields)
{
	var _n = _fields.size;
	if (is_struct(_target))
	{
		var _h = _fields.hashes;
		for (var _i = 0; _i < _n; _i++) struct_set_from_hash(_target, _h[_i], buffer_read(_buffer, buffer_f64));
	}
	else
	{
		var _k = _fields.names;
		for (var _i = 0; _i < _n; _i++) variable_instance_set(_target, _k[_i], buffer_read(_buffer, buffer_f64));
	}
}

// ---------------------------------------------------------------------------------------------------------------- any value

enum __RollnetTag { Undefined = 1, Real, Int64, Text, Truth, Falsehood, List, Struct }

/// Writes a number, string, bool, undefined, or arrays and structs of them. Functions in structs are left out.
function rollnet_write_value(_buffer, _value)
{
	if (is_array(_value))
	{
		var _n = array_length(_value);
		buffer_write(_buffer, buffer_u8, __RollnetTag.List);
		buffer_write(_buffer, buffer_u32, _n);
		for (var _i = 0; _i < _n; _i++) rollnet_write_value(_buffer, _value[_i]);
	}
	else if (is_real(_value)) { buffer_write(_buffer, buffer_u8, __RollnetTag.Real); buffer_write(_buffer, buffer_f64, _value); }
	else if (is_struct(_value))
	{
		var _names = __rollnet_sorted_names(_value), _n = array_length(_names);
		buffer_write(_buffer, buffer_u8, __RollnetTag.Struct);
		var _at = buffer_tell(_buffer), _count = 0;
		buffer_write(_buffer, buffer_u16, 0);
		for (var _i = 0; _i < _n; _i++)
		{
			var _v = _value[$ _names[_i]];
			if (is_method(_v)) continue;
			buffer_write(_buffer, buffer_string, _names[_i]);
			rollnet_write_value(_buffer, _v);
			_count++;
		}
		buffer_poke(_buffer, _at, buffer_u16, _count);
	}
	else if (is_string(_value)) { buffer_write(_buffer, buffer_u8, __RollnetTag.Text); buffer_write(_buffer, buffer_string, _value); }
	else if (is_bool(_value)) buffer_write(_buffer, buffer_u8, _value ? __RollnetTag.Truth : __RollnetTag.Falsehood);
	else if (is_undefined(_value)) buffer_write(_buffer, buffer_u8, __RollnetTag.Undefined);
	else if (is_numeric(_value)) { buffer_write(_buffer, buffer_u8, __RollnetTag.Int64); buffer_write(_buffer, buffer_f64, real(_value)); }
	else throw "rollnet: rollnet_write_value can't save a " + typeof(_value) + " (save instances with a world, or their fields)";
}

/// Reads what rollnet_write_value wrote.
/// @param {any} [into]   the struct or array to fill: it stays the same one, so references to it and its functions keep working
function rollnet_read_value(_buffer, _into = undefined)
{
	switch (buffer_read(_buffer, buffer_u8))
	{
		case __RollnetTag.Real: return buffer_read(_buffer, buffer_f64);
		case __RollnetTag.List:
			var _n = buffer_read(_buffer, buffer_u32), _list = is_array(_into) ? _into : [];
			if (array_length(_list) != _n) array_resize(_list, _n);
			for (var _i = 0; _i < _n; _i++) _list[@ _i] = rollnet_read_value(_buffer, _list[_i]);
			return _list;
		case __RollnetTag.Struct:
			var _m = buffer_read(_buffer, buffer_u16), _struct = is_struct(_into) ? _into : {}, _old = [];
			var _had = is_struct(_into) ? struct_names_count(_into) : 0;
			for (var _i = 0; _i < _m; _i++)
			{
				var _name = buffer_read(_buffer, buffer_string);
				_struct[$ _name] = rollnet_read_value(_buffer, _struct[$ _name]);
				if (_had > 0) array_push(_old, _name);
			}
			// a field that was added after this state was saved goes away again
			if (_had > 0 && struct_names_count(_struct) != _m)
			{
				var _all = struct_get_names(_struct);
				for (var _i = 0; _i < array_length(_all); _i++)
					if (!array_contains(_old, _all[_i]) && !is_method(_struct[$ _all[_i]])) struct_remove(_struct, _all[_i]);
			}
			return _struct;
		case __RollnetTag.Text: return buffer_read(_buffer, buffer_string);
		case __RollnetTag.Truth: return true;
		case __RollnetTag.Falsehood: return false;
		case __RollnetTag.Undefined: return undefined;
		case __RollnetTag.Int64: return int64(buffer_read(_buffer, buffer_f64));
	}
	throw "rollnet: rollnet_read_value found something else in the buffer (is it read in the order it was written?)";
}

/// Struct fields come in a different order on each platform: always the same one here
function __rollnet_sorted_names(_struct)
{
	static _known = {};
	var _names = struct_get_names(_struct), _n = array_length(_names);
	if (_n < 2) return _names;
	var _key = string_join_ext("|", _names), _sorted = _known[$ _key];
	if (_sorted != undefined) return _sorted;
	_sorted = [];
	array_copy(_sorted, 0, _names, 0, _n);
	for (var _i = 1; _i < _n; _i++)
	{
		var _v = _sorted[_i], _j = _i - 1;
		while (_j >= 0 && __rollnet_text_after(_sorted[_j], _v)) { _sorted[_j + 1] = _sorted[_j]; _j--; }
		_sorted[_j + 1] = _v;
	}
	_known[$ _key] = _sorted;
	return _sorted;
}

function __rollnet_text_after(_a, _b)
{
	var _n = min(string_length(_a), string_length(_b));
	for (var _i = 1; _i <= _n; _i++)
	{
		var _d = string_ord_at(_a, _i) - string_ord_at(_b, _i);
		if (_d != 0) return _d > 0;
	}
	return string_length(_a) > string_length(_b);
}

// ---------------------------------------------------------------------------------------------------------------- differences

/// Says where two saved states differ: with the name of the field when both were written by rollnet_write_value, else with the byte
function rollnet_describe_difference(_a, _size_a, _b, _size_b)
{
	var _same = 0, _n = min(_size_a, _size_b);
	while (_same < _n && buffer_peek(_a, _same, buffer_u8) == buffer_peek(_b, _same, buffer_u8)) _same++;
	var _text = "byte " + string(_same) + " (sizes " + string(_size_a) + " and " + string(_size_b) + ")";
	if (_same == _size_a && _same == _size_b) return "no difference";
	var _found = "";
	try
	{
		buffer_seek(_a, buffer_seek_start, 0);
		buffer_seek(_b, buffer_seek_start, 0);
		if (_n < 3 || !__rollnet_is_value(_a, _size_a) || !__rollnet_is_value(_b, _size_b)) return _text;
		_found = __rollnet_find_difference(rollnet_read_value(_a), rollnet_read_value(_b), "");
	}
	catch (_e) { return _text; }
	return _found == "" ? _text : _found;
}

/// Is the whole buffer one value? Walks through it without making anything
function __rollnet_is_value(_b, _size)
{
	buffer_seek(_b, buffer_seek_start, 0);
	var _ok = __rollnet_skip_value(_b, _size, 0) && buffer_tell(_b) == _size;
	buffer_seek(_b, buffer_seek_start, 0);
	return _ok;
}
function __rollnet_skip_value(_b, _size, _depth)
{
	if (buffer_tell(_b) >= _size || _depth > 64) return false;
	switch (buffer_read(_b, buffer_u8))
	{
		case __RollnetTag.Undefined: case __RollnetTag.Truth: case __RollnetTag.Falsehood: return true;
		case __RollnetTag.Real: case __RollnetTag.Int64:
			if (buffer_tell(_b) + 8 > _size) return false;
			buffer_seek(_b, buffer_seek_relative, 8);
			return true;
		case __RollnetTag.Text: return __rollnet_skip_text(_b, _size);
		case __RollnetTag.List:
			if (buffer_tell(_b) + 4 > _size) return false;
			repeat (buffer_read(_b, buffer_u32)) if (!__rollnet_skip_value(_b, _size, _depth + 1)) return false;
			return true;
		case __RollnetTag.Struct:
			if (buffer_tell(_b) + 2 > _size) return false;
			repeat (buffer_read(_b, buffer_u16)) if (!__rollnet_skip_text(_b, _size) || !__rollnet_skip_value(_b, _size, _depth + 1)) return false;
			return true;
	}
	return false;
}
function __rollnet_skip_text(_b, _size)
{
	while (buffer_tell(_b) < _size) if (buffer_read(_b, buffer_u8) == 0) return true;
	return false;
}

function __rollnet_find_difference(_a, _b, _path)
{
	if (is_array(_a) && is_array(_b))
	{
		if (array_length(_a) != array_length(_b)) return _path + ": " + string(array_length(_a)) + " items, then " + string(array_length(_b));
		for (var _i = 0; _i < array_length(_a); _i++)
		{
			var _r = __rollnet_find_difference(_a[_i], _b[_i], _path + "[" + string(_i) + "]");
			if (_r != "") return _r;
		}
		return "";
	}
	if (is_struct(_a) && is_struct(_b))
	{
		var _names = __rollnet_sorted_names(_a);
		for (var _i = 0; _i < array_length(_names); _i++)
		{
			var _here = _path == "" ? _names[_i] : _path + "." + _names[_i];
			if (!struct_exists(_b, _names[_i])) return _here + ": gone the second time";
			var _r = __rollnet_find_difference(_a[$ _names[_i]], _b[$ _names[_i]], _here);
			if (_r != "") return _r;
		}
		var _more = __rollnet_sorted_names(_b);
		for (var _i = 0; _i < array_length(_more); _i++) if (!struct_exists(_a, _more[_i])) return (_path == "" ? "" : _path + ".") + _more[_i] + ": new the second time";
		return "";
	}
	if (typeof(_a) == typeof(_b) && !is_real(_a) && _a == _b) return "";
	if (is_real(_a) && is_real(_b) && !(_a - _b > 0) && !(_a - _b < 0) && string_format(_a, 1, 17) == string_format(_b, 1, 17)) return "";
	return _path + ": " + __rollnet_show(_a) + ", then " + __rollnet_show(_b);
}
function __rollnet_show(_v) { return is_real(_v) && floor(_v) != _v ? string_format(_v, 1, 12) : string(_v); }

// ---------------------------------------------------------------------------------------------------------------- a world of instances

/// Instances that can be made and destroyed during the match and still go back in time.
/// @param {array} kinds             [[object, ["field", ...]], ...]: the number fields of each object that are part of the state
/// @param {string|id.layer} layer   where the instances are
///
/// Use only rollnet_world_add / _remove / _each for them, inside `step`. No Step events, alarms, speed or collision events: GameMaker
/// runs those outside of `step`, and they would not be played again.
function rollnet_world_create(_kinds, _layer)
{
	var _w = { kinds: [], layer: _layer, next: 1, list: [] };
	for (var _i = 0; _i < array_length(_kinds); _i++) array_push(_w.kinds, { object: _kinds[_i][0], fields: rollnet_fields(_kinds[_i][1]) });
	return _w;
}

/// Makes an instance. Fields that are not set yet start at 0.
/// @param {struct} [values]   fields to set
function rollnet_world_add(_world, _object, _x, _y, _values = undefined)
{
	for (var _k = 0; _k < array_length(_world.kinds); _k++)
	{
		if (_world.kinds[_k].object != _object) continue;
		var _inst = __rollnet_world_make(_world, _k, _world.next, _x, _y);
		_world.next++;
		if (_values != undefined)
		{
			var _names = struct_get_names(_values);
			for (var _i = 0; _i < array_length(_names); _i++) variable_instance_set(_inst, _names[_i], _values[$ _names[_i]]);
		}
		array_push(_world.list, _inst);
		return _inst;
	}
	throw "rollnet: this object is not one of the world's kinds";
}

function __rollnet_world_make(_world, _kind, _uid, _x, _y)
{
	var _inst = instance_create_layer(_x, _y, _world.layer, _world.kinds[_kind].object);
	var _names = _world.kinds[_kind].fields.names;
	for (var _i = 0; _i < array_length(_names); _i++) if (!variable_instance_exists(_inst, _names[_i])) variable_instance_set(_inst, _names[_i], 0);
	_inst.rollnet_uid = _uid;
	_inst.rollnet_kind = _kind;
	return _inst;
}

/// Destroys an instance of the world (its Destroy and Clean Up events run, also when it comes back later as a new instance)
function rollnet_world_remove(_world, _inst)
{
	for (var _i = array_length(_world.list) - 1; _i >= 0; _i--)
	{
		if (_world.list[_i] != _inst) continue;
		array_delete(_world.list, _i, 1);
		instance_destroy(_inst);
		return;
	}
}

/// Calls a function for every instance of an object, oldest first: the same order on every device (`with` promises none after a rollback)
/// @param {function} call   gets the instance
function rollnet_world_each(_world, _object, _call)
{
	var _list = [];
	for (var _i = 0; _i < array_length(_world.list); _i++) if (_world.kinds[_world.list[_i].rollnet_kind].object == _object) array_push(_list, _world.list[_i]);
	for (var _i = 0; _i < array_length(_list); _i++) if (instance_exists(_list[_i])) _call(_list[_i]);
}

function rollnet_world_count(_world) { return array_length(_world.list); }

function rollnet_world_write(_world, _buffer)
{
	var _n = array_length(_world.list);
	buffer_write(_buffer, buffer_u32, _world.next);
	buffer_write(_buffer, buffer_u16, _n);
	for (var _i = 0; _i < _n; _i++)
	{
		var _inst = _world.list[_i];
		buffer_write(_buffer, buffer_u32, _inst.rollnet_uid);
		buffer_write(_buffer, buffer_u8, _inst.rollnet_kind);
		buffer_write(_buffer, buffer_f64, _inst.x);
		buffer_write(_buffer, buffer_f64, _inst.y);
		rollnet_write_fields(_buffer, _inst, _world.kinds[_inst.rollnet_kind].fields);
	}
}

/// Goes back to the written instances: the ones that still exist are kept, others come back as new ones or go away
function rollnet_world_read(_world, _buffer)
{
	_world.next = buffer_read(_buffer, buffer_u32);
	var _n = buffer_read(_buffer, buffer_u16), _old = _world.list, _at = 0, _new = array_create(_n, noone);
	for (var _i = 0; _i < _n; _i++)
	{
		var _uid = buffer_read(_buffer, buffer_u32), _kind = buffer_read(_buffer, buffer_u8), _x = buffer_read(_buffer, buffer_f64), _y = buffer_read(_buffer, buffer_f64);
		// both lists are in the order of their numbers
		while (_at < array_length(_old) && (!instance_exists(_old[_at]) || _old[_at].rollnet_uid < _uid))
		{
			if (instance_exists(_old[_at])) instance_destroy(_old[_at]);
			_at++;
		}
		var _inst;
		if (_at < array_length(_old) && _old[_at].rollnet_uid == _uid && _old[_at].rollnet_kind == _kind) { _inst = _old[_at]; _at++; }
		else _inst = __rollnet_world_make(_world, _kind, _uid, _x, _y);
		_inst.x = _x;
		_inst.y = _y;
		rollnet_read_fields(_buffer, _inst, _world.kinds[_kind].fields);
		_new[_i] = _inst;
	}
	for (; _at < array_length(_old); _at++) if (instance_exists(_old[_at])) instance_destroy(_old[_at]);
	_world.list = _new;
}

/// Destroys all of the world's instances
function rollnet_world_clear(_world)
{
	for (var _i = 0; _i < array_length(_world.list); _i++) if (instance_exists(_world.list[_i])) instance_destroy(_world.list[_i]);
	_world.list = [];
	_world.next = 1;
}
