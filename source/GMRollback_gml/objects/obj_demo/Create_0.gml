// the test scripts start the same program: they put a file or a switch beside it
if (file_exists("demo_switches.txt") || ui_has_switch("autotest") || game_setting("autotest") == "1") { room_goto(rm_test); instance_destroy(); }
else if (game_setting("net") != "") { room_goto(rm_net_test); instance_destroy(); }
else demo_create();
