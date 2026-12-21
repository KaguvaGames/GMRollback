if (session != undefined) { rollnet_destroy(session); session = undefined; }        // first: it still says goodbye
event_inherited();
if (buffer_exists(rollnet_tx)) buffer_delete(rollnet_tx);
