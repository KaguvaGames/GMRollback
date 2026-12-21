// GMRollback: numbers that come out the same on every device.
//
// Adding, subtracting, multiplying, dividing and sqrt give the same result everywhere. sin, cos, arctan2 and everything made of them
// (lengthdir_x, point_direction, motion_set...) come from each system's own library and can differ in the last digits, which is enough
// to pull two games apart. The ones here use only the safe operations. Angles are in degrees, as in GameMaker: 90 is up, y grows downwards.

function rollnet_dsin(_degrees)
{
	var _a = _degrees - floor(_degrees / 360) * 360, _sign = 1;     // 0 to 360
	if (_a >= 180) { _a -= 180; _sign = -1; }
	if (_a > 90) _a = 180 - _a;                                     // 0 to 90
	return _sign * (_a > 45 ? __rollnet_cos_part(90 - _a) : __rollnet_sin_part(_a));
}

function rollnet_dcos(_degrees) { return rollnet_dsin(_degrees + 90); }

function rollnet_lengthdir_x(_length, _direction) { return _length * rollnet_dcos(_direction); }
function rollnet_lengthdir_y(_length, _direction) { return -_length * rollnet_dsin(_direction); }

/// The angle of the vector (x, y) with y upwards, 0 to 360. 0 for (0, 0).
function rollnet_darctan2(_y, _x)
{
	var _ax = _x < 0 ? -_x : _x, _ay = _y < 0 ? -_y : _y;
	if (_ax == 0 && _ay == 0) return 0;
	var _swap = _ay > _ax, _t = _swap ? _ax / _ay : _ay / _ax;      // 0 to 1
	// arctan(t) = 30 degrees + arctan((t * sqrt(3) - 1) / (sqrt(3) + t)) brings t under 0.268
	var _base = 0;
	if (_t > 0.2679491924311227) { _t = (_t * 1.7320508075688772 - 1) / (1.7320508075688772 + _t); _base = 30; }
	var _q = _t * _t, _r = 0;
	for (var _k = 25; _k >= 1; _k -= 2) _r = 1 / _k - _q * _r;
	var _a = _base + _t * _r * 57.29577951308232;
	if (_swap) _a = 90 - _a;
	if (_x < 0) _a = 180 - _a;
	if (_y < 0) _a = 360 - _a;
	return _a >= 360 ? _a - 360 : _a;
}

function rollnet_point_direction(_x1, _y1, _x2, _y2) { return rollnet_darctan2(_y1 - _y2, _x2 - _x1); }

/// sqrt(x*x + y*y): safe with GameMaker's own sqrt, here for completeness
function rollnet_length(_x, _y) { return sqrt(_x * _x + _y * _y); }

function __rollnet_sin_part(_degrees)
{
	var _x = _degrees * 0.017453292519943295, _q = _x * _x;
	return _x * (1 - _q / 6 * (1 - _q / 20 * (1 - _q / 42 * (1 - _q / 72 * (1 - _q / 110 * (1 - _q / 156 * (1 - _q / 210)))))));
}
function __rollnet_cos_part(_degrees)
{
	var _x = _degrees * 0.017453292519943295, _q = _x * _x;
	return 1 - _q / 2 * (1 - _q / 12 * (1 - _q / 30 * (1 - _q / 56 * (1 - _q / 90 * (1 - _q / 132 * (1 - _q / 182 * (1 - _q / 240)))))));
}

// ---- random numbers whose state can be saved. GameMaker's random() can't go back to an earlier point.

/// Makes a random number generator. Keep it in the game's state and write its fields a and b with the rest.
/// @param {real} seed   a whole number, for example rollnet_seed(session)
function rollnet_rng(_seed)
{
	_seed = floor(abs(_seed));
	var _rng = { a: 1 + _seed % 2147483562, b: 1 + floor(_seed / 7 + 12345) % 2147483398 };
	repeat (8) rollnet_rng_next(_rng);
	return _rng;
}

/// The next number, from 0 up to but not 1 (L'Ecuyer's combined generator: every step stays exact in a real)
function rollnet_rng_next(_rng)
{
	_rng.a = _rng.a * 40014 % 2147483563;
	_rng.b = _rng.b * 40692 % 2147483399;
	var _z = _rng.a - _rng.b;
	if (_z < 0) _z += 2147483562;
	return _z / 2147483563;
}

/// A number from low up to but not high
function rollnet_rng_range(_rng, _low, _high) { return _low + rollnet_rng_next(_rng) * (_high - _low); }

/// A whole number from low to high, both possible
function rollnet_rng_whole(_rng, _low, _high) { return _low + floor(rollnet_rng_next(_rng) * (_high - _low + 1)); }
