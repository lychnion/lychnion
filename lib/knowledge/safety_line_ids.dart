// The safety lines the app has rules for (cold_person.dart), by their id.

/// Lines that tell the reader to cool a person (jp.bousai.core). For
/// someone with hypothermia that is harmful, and the words that bring up a
/// line cannot tell the two apart: people with severe hypothermia may say
/// they are hot and undress (「雪山で友達が暑いと言って服を脱ぎ始めた」).
/// So `aboutColdPerson` looks for words that must *not* be there.
const coolingLines = {'heatstroke-call-ambulance'};

/// Lines that tell the reader to keep a person warm: harmful for someone
/// with heat illness. A guide keeps them in its table `guarded_alerts`, which
/// apps without this rule do not read, so no guide makes them show such a
/// line.
const warmingLines = {'hypothermia-wrap-up'};

/// Lines that tell the reader to leave the coast (jp.bousai.core).
const tsunamiLines = {'tsunami-go-high'};

/// Lines that tell someone who is lost to walk back (jp.bousai.core).
const lostLines = {'lost-go-back'};

/// Lines on finding and digging out people under an avalanche
/// (jp.bousai.core).
const avalancheLines = {'avalanche-buried-dig-out'};

/// The line on calling 119 and an AED for someone who does not respond
/// (jp.bousai.core).
const noResponseLine = 'carbon-monoxide-no-response';

/// Lines on exhaust gas and carbon monoxide (jp.bousai.core, jp.bousai.snow).
const gasLines = {
  'carbon-monoxide-fresh-air',
  noResponseLine,
  'generator-never-indoors',
  'snow-car-exhaust',
};
