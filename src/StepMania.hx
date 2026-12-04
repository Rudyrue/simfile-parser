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
			if (line.startsWith('//')) continue;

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
				case 'OFFSET': OFFSET = Std.parseFloat(value);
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
		Sys.println('Offset: ${OFFSET * 1000}ms');
		Sys.println('Selectable: $SELECTABLE');

		Sys.println('Tempo Changes: [');
		for (change in BPMS) {
			Sys.println('Time: ' + Std.int(change.time) + 'ms | Beat: ' + change.beat + ' | Tempo: ' + change.tempo);
		}
		Sys.println(']');

		Sys.println('');

		Sys.println('Stops: [');
		for (stop in STOPS) {
			Sys.println('Time: ' + Std.int(stop.time) + 'ms | Beat: ' + stop.beat + ' | Duration: ' + (stop.duration * 1000) + 'ms');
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

		for (event in events) {
			if (event.isStop) {
				Sys.println('StepMania Stop');
				Sys.println('Time: ' + event.time + 'ms');
				Sys.println('Beat: ' + event.beat);
				Sys.println('');
			} else {
				Sys.println('StepMania Tempo Change');
				Sys.println('Time: ' + event.time + 'ms');
				Sys.println('Beat: ' + event.beat);
				Sys.println('');
			}
		}

		// schizo ass math i swear
		return function(beat:Float):Float {
			var event = events[0];
			var tempo:Float = bpms[0].value;

			for (nextEvent in events) {
				// we found an event that's directly at this row,
				// just take it and be done
				//
				// ps
				// i fucking hate floating point imprecision
				if (equal(beat, nextEvent.beat)) {
					event = nextEvent;
					break;
				}

				// this event is ahead of where we're currently at,
				// so just be done with the search
				if (nextEvent.beat > beat) break;

				// we're probably a little bit ahead of the intial event, so
				// just keep going like usual
				event = nextEvent;

				// if this event is a bpm change,
				// keep the tempo for later
				if (!event.isStop) tempo = event.value;
			}

			var crotchet:Float = 60000 / tempo;
			var skippedTime:Float = 0.0;
			if (event.isStop && !equal(beat, event.beat)) {
				skippedTime = event.value;
			}

			return event.time + ((beat - event.beat) * crotchet) + skippedTime;
			//return 0;
		};
	}

	function parseNotes(content:String, keyCount:Int):Array<StepManiaNote> {
		var notes:Array<StepManiaNote> = [];
		
		var rawNotes:String = content.substr(content.lastIndexOf(':') + 1, content.length).trim();

		var beat:Float = 0.0;
		var crotchet:Float = 60000 / BPMS[0].tempo;
		var length:Float = 0.0;

		for (measure in rawNotes.split(',')) {
			var snap:Int = Std.int(measure.length / keyCount);
			var lane:Int = 0;
			
			Sys.println('new measure, $snap rows');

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

						Sys.println('time for this note: ' + time + 'ms');

					// hold head
					case '2':
						notes.push({
							time: time,
							lane: lane,
							type: 'Hold',
							length: length
						});

					// roll head
					case '4':
						notes.push({
							time: time,
							lane: lane,
							type: 'Roll',
							length: length
						});

					// hold/roll end
					case '3':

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