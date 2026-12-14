import sys.io.File;
import sys.FileSystem;

using StringTools;

@:structInit
@:publicFields
class StepManiaBeatValuePair {
	var beat:Float = 0.0;
	var value:Float = 0.0;
}

@:structInit
@:publicFields
class StepManiaBPMChange {
	var time:Float = 0.0;
	var beat:Float = 0.0;
	var tempo:Float = 0.0;

	function toString() {
		return 'StepMania Tempo Change | Time: ' + time + 'ms | Beat: ' + beat;
	}
}

@:structInit
@:publicFields
class StepManiaStop {
	var time:Float = 0.0;
	var beat:Float = 0.0;
	var duration:Float = 0.0;

	function toString() {
		return 'StepMania Stop | Time: ' + time + 'ms | Beat: ' + beat;
	}
}

@:structInit
@:publicFields
class StepManiaChart {
	var type:String = '';
	var stepper:String = '';
	var difficulty:String = '';
	var rating:Int = 0;
	var notes:Array<StepManiaNote> = [];
}

@:structInit
@:publicFields
class StepManiaNote {
	var time:Float = 0.0;
	var lane:Int = 0;
	var length:Float = 0.0;
	var type:String = '';
}

class StepMania {
	public function new() {}

	public var TITLE:String = '';
	public var SUBTITLE:String = '';
	public var ARTIST:String = '';
	public var TITLETRANSLIT:String = '';
	public var SUBTITLETRANSLIT:String = '';
	public var ARTISTTRANSLIT:String = '';
	public var GENRE:String = '';
	public var CREDIT:String = '';
	public var MUSIC:String = '';
	public var BANNER:String = '';
	public var BACKGROUND:String = '';
	public var CDTITLE:String = '';

	// the point at which the sample starts in seconds
	public var SAMPLESTART:Float = 0.0;

	// how long the sample lasts in seconds
	public var SAMPLELENGTH:Float = 0.0;

	public var SELECTABLE:Bool = true;

	// the offset for this file in seconds
	public var OFFSET:Float = 0.0;

	public var BPMS:Array<StepManiaBPMChange> = [];
	public var STOPS:Array<StepManiaStop> = [];
	public var NOTES:Map<String, StepManiaChart> = [];

	var beatToTime:(Float) -> Float;

	public function load(path:String) {
		//if (!FileSystem.exists(path)) return;

		var text:String = File.getContent(path);

		final regex = ~/(\/\/).+/;
		var content:String = text.split("\n").map((line) -> return regex.replace(line, "").rtrim()).join('');

		var rawNotes:Array<String> = [];

		// because Reflect.hasField() doesn't work for some reason
		var fields = Reflect.fields(this);

		for (line in content.split(';')) {
			if (line.startsWith('//')) {
				trace('found comment skipping');
				continue;
			}

			var key:String = line.substring(1, line.indexOf(':'));
			var value:String = line.substring(key.length + 2, line.length);

			switch key {
				default:
					if (fields.contains(key)) {
						Reflect.setField(this, key, value);
					}

				case 'SAMPLESTART': SAMPLESTART = Std.parseFloat(value);
				case 'SAMPLELENGTH': SAMPLELENGTH = Std.parseFloat(value);
				case 'SELECTABLE': SELECTABLE = value == 'YES';
				case 'OFFSET': OFFSET = Std.parseFloat(value) * 1000;
				case 'BPMS', 'STOPS': parseTags(key, value);
				case 'NOTES': rawNotes.push(value);

				// don't remember how these work so they're going unused for now
				case 'BGCHANGES', 'FGCHANGES':
			}
		}

		beatToTime = parseTimingData();

		for (chart in rawNotes) {
			var content:Array<String> = chart.split('     ');

			var type:String = content[1];
			type = type.substr(0, type.length - 1);

			var stepper:String = content[2];
			stepper = stepper.substr(0, stepper.length - 1);

			var difficulty:String = content[3];
			difficulty = difficulty.substr(0, difficulty.length - 1);

			var rating:Int = Std.parseInt(content[4]);

			var keyCount:Int = switch type {
				default: 4;
				case 'dance-double': 8;
			}

			NOTES.set(difficulty, {
				type: type,
				difficulty: difficulty,
				stepper: stepper,
				rating: rating,
				notes: parseNotes(chart, keyCount)
			});
		}
		rawNotes.resize(0);
		rawNotes = null;

		Sys.println('Title: $TITLE');
		Sys.println('Offset: ${OFFSET}ms');
		Sys.println('Selectable: $SELECTABLE');

		Sys.println('Tempo Changes: [');
		for (change in BPMS) {
			Sys.println('Time: ' + Std.int(change.time) + 'ms | Beat: ' + change.beat + ' | Tempo: ' + change.tempo);
		}
		Sys.println(']');

		Sys.println('');

		Sys.println('Stops: [');
		for (stop in STOPS) {
			Sys.println('Time: ' + Std.int(stop.time) + 'ms | Beat: ' + stop.beat + ' | Duration: ' + stop.duration + 'ms');
		}
		Sys.println(']');
		Sys.println('');

		for (key => chart in NOTES) {
			var noteCount:Int = 0;
			var tapCount:Int = 0;
			var holdCount:Int = 0;
			var rollCount:Int = 0;
			var fakeCount:Int = 0;
			var mineCount:Int = 0;

			for (note in chart.notes) {
				switch note.type {
					default: 
						tapCount++;
						noteCount++;

					case 'Hold':
						noteCount++;
						holdCount++;

					case 'Roll':
						noteCount++;
						rollCount++;

					case 'Fake': 
						fakeCount++;

					case 'Mine':
						mineCount++;
				}
			}

			Sys.println('Metadata for difficulty "$key":');
			Sys.println('Type: ' + chart.type);
			Sys.println('Stepper: ' + chart.stepper);
			Sys.println('Rating: ' + chart.rating);
			Sys.println('Note count: ' + noteCount);
			Sys.println('Tap count: ' + tapCount);
			Sys.println('Hold count: ' + holdCount);
			Sys.println('Roll count: ' + rollCount);
			Sys.println('Fake count: ' + fakeCount);
			Sys.println('Mine count: ' + mineCount);
		}
	}

	var tags:Map<String, Array<StepManiaBeatValuePair>> = [];

	function parseTags(name:String, listStr:String) {
		var result:Array<StepManiaBeatValuePair> = [];
		var list:Array<String> = listStr.split(',');

		// ok so
		// for some fucking reason
		// String.split() fucking sucks in haxe
		// and if the string you're splitting doesn't actually contain
		// that set of characters
		// it'll make a "blank" array
		// that actually has 1 member in it
		//
		// so for files with no stops that immediately fucks them over
		// because that "blank" member gets parsed as an actual stop
		// causing both the duration and time of the stop to be NaN
		// haxe kindly go fuck yourself
		if (list.length == 1 && list[0].length == 0) {
			list.resize(0);
		}

		for (obj in list) {
			var split:Array<String> = obj.split('=');
			var beat:Float = Std.parseFloat(split[0]);
			var value:Float = Std.parseFloat(split[1]);
						
			result.push({
				beat: beat,
				value: value
			});
		}

		result.sort((a, b) -> Std.int(a.beat - b.beat));
		tags.set(name, result);
	}

	public static inline var EPSILON:Float = 0.0000001;
	function equal(valueA:Float, valueB:Float, diff:Float = EPSILON):Bool {
		return Math.abs(valueA - valueB) <= diff;
	}

	// credits to rappergf for like
	//
	// this entire function
	// :sob:
	// mainly because of stops
	function parseTimingData() {
		var bpms:Array<StepManiaBeatValuePair> = tags['BPMS'];
		var stops:Array<StepManiaBeatValuePair> = tags['STOPS'] ?? [];

		var events:Array<{time:Float, beat:Float, isStop:Bool, value:Float}> = [];

		for (p in bpms) {
			events.push({time: 0, beat: p.beat, isStop: false, value: p.value});
		}

		for (p in stops) {
			events.push({time: 0, beat: p.beat, isStop: true, value: p.value * 1000});
		}

		events.sort((a, b) -> a.beat < b.beat ? -1 : (a.beat > b.beat ? 1 : (a.isStop ? 1 : -1)));

		var time:Float = 0.0;
		var lastBeat:Float = 0.0;
		var tempo:Float = bpms[0].value;
		var crotchet:Float = 60000 / tempo;
		for (i => change in events) {
			time += (change.beat - lastBeat) * crotchet;
			lastBeat = change.beat;

			if (change.isStop) {
				STOPS.push({
					time: time,
					beat: change.beat,
					duration: change.value
				});

				change.time = time;
				time += change.value;
			} else {
				crotchet = 60000 / change.value;
				tempo = change.value;

				BPMS.push({
					time: time,
					beat: change.beat,
					tempo: tempo
				});

				change.time = time;
			}
		}

		// schizo ass math i swear
		return function(beat:Float):Float {
			var event = events[0];
			var tempo:Float = BPMS[0].tempo;

			for (nextEvent in events) {
				// this is now the next iteration,
				// double check that this new event isn't past the 
				// beat we're checking for
				if (nextEvent.beat > beat) break;

				// this could be the next event to use, so
				// set it just in case
				event = nextEvent;

				// the next event could be a stop, so cache the tempo
				// just in case
				if (!nextEvent.isStop) tempo = nextEvent.value;
			}

			var crotchet:Float = 60000 / tempo;
			var skippedTime:Float = 0.0;

			//if (event.isStop && event.beat < beat) {
			if (event.isStop && !equal(beat, event.beat)) {
				skippedTime = event.value;
			}

			return event.time + ((beat - event.beat) * crotchet) + skippedTime;
		};
	}

	function parseNotes(content:String, keyCount:Int):Array<StepManiaNote> {
		var notes:Array<StepManiaNote> = [];
		
		var rawNotes:String = content.substr(content.lastIndexOf(':') + 1, content.length).trim();

		var beat:Float = 0.0;
		var crotchet:Float = 60000 / BPMS[0].tempo;
		var length:Float = 0.0;

		var curHolds:Array<StepManiaNote> = [for (i in 0 ... keyCount) null];

		for (measure in rawNotes.split(',')) {
			var snap:Int = Std.int(measure.length / keyCount);
			var lane:Int = 0;

			for (code in measure) {
				var time:Float = beatToTime(beat);
				switch String.fromCharCode(code) {
					default:

					// taps
					case '1':
						notes.push({
							time: time,
							lane: lane
						});

					// hold head
					case '2':
						var hold:StepManiaNote = {
							time: time,
							lane: lane,
							type: 'Hold',
						};
						notes.push(hold);
						curHolds[lane] = hold;

					// roll head
					case '4':
						var roll:StepManiaNote = {
							time: time,
							lane: lane,
							type: 'Roll',
						};
						notes.push(roll);
						curHolds[lane] = roll;

					// hold/roll end
					case '3':
						var hold:StepManiaNote = curHolds[lane];
						hold.length = time - hold.time;

						curHolds[lane] = null;

					// mine
					case 'M':
						notes.push({
							time: time,
							lane: lane,
							type: 'Mine'
						});

					// fake
					case 'F':
						notes.push({
							time: time,
							lane: lane,
							type: 'Fake'
						});
				}

				lane++;
				if (lane >= keyCount) {
					lane = 0; // we're on a new row so reset the lane count

					beat += 4 / snap;
				}
			}
		}

		return notes;
	}
}