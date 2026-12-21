draw_set_color(c_white);
draw_text(8, 8, problem != "" ? problem : (session == undefined ? "Waiting for the other player" : "Player " + string(place + 1) + ", ping " + string(round(rollnet_stats(session, 1 - place).ping)) + " ms"));
if (game == undefined) return;
for (var _i = 0; _i < game.count; _i++)
{
	var _p = game.players[_i];
	draw_set_color(_i == place ? c_orange : c_aqua);
	draw_circle(_p.px, _p.py, GAME_R, false);
	draw_text(8 + _i * 60, 28, _p.points);
}
draw_set_color(c_yellow);
draw_circle(game.spark_x, game.spark_y, 7, false);
draw_set_color(c_white);
