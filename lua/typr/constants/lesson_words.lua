-- Word lists for the key by key lessons, bundled so lessons work offline.
-- Complements constants/words.lua with many short, common words so early lessons
-- (few letters unlocked) still have real words to type.

local words = [[
a am an as at be by do go he hi if in is it me my no of oh ok on or ox so to up us we

ace act add ads aft age ago aid ail aim air ale all and ant any ape apt arc are ark arm art ash ask ate awe axe
bad bag ban bar bat bay bed bee beg bet bib bid big bin bit bow box boy bud bug bun bus but buy cab can cap car
cat cod cog cop cot cow cry cub cue cup cut dab dad day den dew did die dig dim din dip doe dog dot dry due dug
dye ear eat ebb egg ego elf elk elm end era eve ewe eye fad fan far fat fax fed fee few fig fin fir fit fix flu
fly foe fog for fox fry fun fur gag gal gap gas gel gem get gig gnu got gum gun gut guy gym had ham has hat hay
hem hen her hid him hip his hit hog hop hot how hub hue hug hum hut ice icy ill imp ink inn ion ire irk its ivy
jab jag jam jar jaw jay jet jig job jog jot joy jug jut keg key kid kin kit lab lad lag lap law lax lay led leg
let lid lie lip lit log lot low mad man map mat may men met mid mix mob mom mop mud mug nab nag nap net new nib
nil nip nod nor not now nut oak oar oat odd ode off oil old one opt orb ore our out owe owl own pad pal pan pat
paw pay pea peg pen pet pie pig pin pit ply pod pop pot pro pry pub pun pup put rag ram ran rap rat raw ray red
rib rid rig rim rip rob rod rot row rub rug run rut rye sad sag sap sat saw say sea see set sew she shy sin sip
sir sit six ski sky sly sob son sow soy spa spy sub sum sun tab tad tag tan tap tar tea tee ten the tie tin tip
toe ton too top tow toy try tub tug two urn use van vat vet via vie vow wad wag war was wax way web wed wet who
why wig win wit woe wok won woo wow yak yam yap yes yet yew you zap zen zip zoo

alas fall hall gall lash dash gash sash hash flag glad half lass sags fads lads dads gals jags lags hags
able ache acid acre aged aide also arch area army away baby back bake bald ball band bank bare bark barn base
bath bead beak beam bean bear beat beef been bell belt bend best bike bill bind bird bite blow blue blur boat
body boil bold bolt bond bone book boom boot bore born boss both bowl bulb bull burn bury bush busy cake calf
call calm came camp cane card care cart case cash cast cave cell chat chef chin chip chop cite city clam clap
claw clay clip club clue coal coat code coil coin cold come cone cook cool cope copy cord core cork corn cost
cozy crab crew crop crow cube curb cure curl cute damp dare dark dart data date dawn days dead deaf deal dear
debt deck deed deep deer desk dial dice diet dime dine dirt dish disk dive dock does doll dome done door dose
dove down drag draw drew drip drop drum dual duck dull dune dusk dust duty each earn ease east easy echo edge
edit else envy epic even ever exam exit face fact fade fail fair fake fame farm fast fate fear feat feed feel
feet fell felt fern file fill film find fine fire firm fish fist five flap flat flaw flea fled flew flip flow
foam fold folk fond font food fool foot ford fork form fort four free frog from fuel full fuse gain gale game
gang gate gave gaze gear gift girl give glow glue goal goat gold golf gone good gown grab gray grew grid grim
grin grip grow gulf gust hair halt hand hang hard hare harm harp hate haul have hawk head heal heap hear heat
heel held helm help herb herd here hero hide high hike hill hint hire hold hole holy home hood hook hope horn
hose host hour huge hull hung hunt hurt hush idea idle inch into iron isle item jail jazz jeep jest join joke
jolt jump junk jury just keen keep kept kick kind king kiss kite knee knew knit knob knot know lace lack lady
laid lake lamb lamp land lane last late lawn lazy lead leaf leak lean leap left lend lens less life lift like
lily limb lime limp line link lion list live load loaf loan lock loft logo lone long look loop lord lose loss
lost loud love luck lump lung lure lush made mail main make male mall malt many mark mask mass mast mate math
meal mean meat meet melt memo menu mere mesh mild mile milk mill mind mine mint miss mist mode mold mole monk
mood moon more moss most moth move much mule must myth nail name navy near neat neck need nest news next nice
nine node none noon norm nose note noun oath obey odor once only onto open oral oven over pace pack page paid
pail pain pair pale palm park part pass past path peak pear peel pick pier pike pile pill pine pink pipe plan
play plea plot plow plug plum plus poem poet pole poll pond pony pool poor pork port pose post pour pray prey
prop pull pump pure push quit quiz race rack raft rage raid rail rain ramp rank rare rash rate read real rear
reef rely rent rest rice rich ride ring riot rise risk road roam roar robe rock rode role roll roof room root
rope rose rude rule rush rust safe sage said sail sake salt same sand sang save scan seal seat seed seek seem
seen self sell send sent ship shoe shop shot show shut sick side sigh sign silk sing sink site size skin skip
slab slam slap sled slid slim slip slot slow snap snow soak soap sock soda sofa soft soil sold sole solo some
song soon sore sort soul soup sour span spin spot star stay stem step stir stop such suit sure swan swap swim
tack tail take tale talk tall tame tank tape task team tear tell tend tent term test text than that them then
they thin this tide tidy tile till time tiny tire toad told toll tomb tone took tool torn tour town trap tray
tree trim trip true tube tuck tune turn twin type unit upon urge used user vast verb very vest view vine visa
void vote wade wage wait wake walk wall wand want warm warn wash wasp wave wavy weak wear weed week well went
were west what when whip wide wife wild will wind wine wing wire wise wish with wolf wood wool word wore work
worm worn wrap yard yarn year yell yoga yolk your zero zone zoom

flask flash glass salad shall falls halls slash salsa
about above actor adult after again agent agree ahead alarm album alert alike alive allow alone along alter
among angel anger angle angry ankle apple apply apron arena argue arise arrow aside asset atlas audio avoid
award aware awful bacon badge baker basic basin batch beach beard beast begin being belly below bench berry
birth black blade blame bland blank blast blaze bleak blend bless blind blink block blond blood bloom blown
board boast bonus boost booth bound brain brake brand brass brave bread break breed brick bride brief bring
brisk broad broke brook broom brown brush buddy build built bunch burst cabin cable camel canal candy canoe
cargo carry carve catch cause cedar chain chair chalk charm chart chase cheap check cheek cheer chess chest
chick chief child chill choir chord chose civic civil claim class clean clear clerk click cliff climb clock
close cloth cloud clown coach coast cocoa color comet coral couch could count court cover crack craft crane
crash crate crawl crazy cream creek crisp cross crowd crown crude crumb crush crust cubic curve cycle daily
dairy daisy dance dealt debut decay delay dense depth diary dirty ditch dizzy dodge donor doubt dough dozen
draft drain drama drank drawn dread dream dress dried drift drill drink drive drone drove dusty dwarf eager
eagle early earth easel eaten eight elbow elder elect elite empty enemy enjoy enter entry equal error essay
event every exact exist extra fable faint fairy faith false fancy feast fence ferry fetch fever field fiery
fifth fifty fight final first flake flame fleet flick fling float flock flood floor flour fluid flush flute
focus foggy force forge forth forty forum found frame fresh front frost fruit fully funny fuzzy gauge ghost
giant gleam glide globe gloom glory glove going grace grade grain grand grant grape graph grasp grass grave
gravy great greed green greet grief grill grind groom gross group grove growl guard guess guest guide habit
happy hardy harsh hasty hatch haunt haven heard heart heavy hedge hello hence hobby honey honor horse hotel
hound house hover human humid humor hurry ideal image index inner input irony issue ivory jelly jewel joint
jolly judge juice juicy jumbo kayak knife knock known label labor lance large laser latch later laugh layer
learn lease least leave ledge legal lemon level lever light limit linen liner llama local lodge logic loose
lover lower loyal lucky lunar lunch lying magic major maker manor maple march match maybe mayor meant medal
media melon mercy merit merry metal meter might minor minus misty mixed model moist money month moral motor
mound mount mouse mouth movie muddy music nerve never newly night ninja noble noise north notch novel nurse
nylon oasis ocean offer often olive onion opera orbit order organ other otter ought ounce outer owner oxide
ozone paint panel panic paper party pasta paste patch pause peace peach pearl pedal penny perch phase phone
photo piano piece pilot pinch pitch pixel pizza place plain plane plant plate plaza plead pluck plumb plump
point polar porch pound power press price pride prime print prior prize probe proof proud prove prune pulse
punch pupil puppy purse queen query quest quick quiet quilt quite quota quote radar radio rainy raise rally
ranch range rapid ratio raven reach react ready realm rebel refer relax relay renew reply rider ridge rifle
right rigid rinse ripen risky rival river roast robin robot rocky rough round route royal rugby ruler rural
rusty sadly saint sandy sauce scale scarf scene scent scone scoop score scout scrap scrub seize sense serve
setup seven shade shake shape share shark sharp shave sheep sheet shelf shell shift shine shirt shock shore
short shout shrub sight silly since sixth skate skill skirt skull sleek sleep slice slide slope small smart
smell smile smoke snack snake sneak solar solid solve sorry sound south space spare spark speak speed spell
spend spice spike spill spine spoke spoon sport spray squad stack staff stage stain stair stake stale stall
stamp stand stare start state steak steam steel steep steer stick stiff still sting stock stone stool storm
story stove straw strip study stuff style sugar sunny super surge swamp swarm sweat sweep sweet swift swing
sword table taken taste teach teeth tempo tenth thank theme there these thick thief thing think third thorn
those three threw throw thumb tiger tight timer tired title toast today token tooth topic torch total touch
tough tower trace track trade trail train trait treat trend trial tribe trick tried troop truck truly trunk
trust truth tulip tutor twice twist uncle under union unity until upper upset urban usage usual valid value
valve vapor vault venue verse video vigor vinyl visit vital vivid vocal voice voter wagon waist watch water
weary weave wedge whale wheat wheel where which while whisk white whole whose widen width witty woman world
worry worth would wound woven wrist write wrong yacht yeast yield young youth zebra

absent accept across action active actual advice afford afraid agenda almost always amount animal annual
answer anyone anyway appeal appear around arrive artist aspect assist attach attend author autumn avenue
backup ballad banana banner barrel basket battle beauty become before behind belong better beyond bitter
bottle bottom bounce branch breath breeze bridge bright broken bronze bubble bucket budget bundle burden
butter button camera candle canvas carbon career carpet carrot castle casual cattle center chance change
charge cheese cherry choice choose circle clever client closet coffee collar colony column comedy common
copper corner cotton county couple course cousin create credit crisis cruise custom damage dancer danger
dealer debate decade decide defend degree delete demand design desert detail device dinner direct divide
doctor dollar domain double dragon drawer driver during easily editor effect effort eighty either eleven
empire enable energy engine enough entire escape estate excuse expand expect expert export extend fabric
factor fairly falcon family famous farmer father fellow female fiddle figure finger finish flight flower
follow forest forget formal fossil frozen future galaxy garage garden garlic gather gentle giggle ginger
global golden ground growth guitar hammer handle happen harbor health heaven height helmet hidden holder
hollow honest hunger hunter impact income indeed infant inform injury insect inside invite island itself
jacket jersey jigsaw jungle junior kettle kidney kitten ladder laptop lately launch lawyer leader league
legend lesson letter linear liquid listen little lively living locker lonely lovely luxury magnet manage
manner marble margin market master matter meadow medium member memory mental mentor method middle minute
mirror mobile modern moment monkey mostly mother motion museum mutual myself narrow nation native nature
nearby nearly needle nephew nobody normal notice number object obtain office orange origin output oxygen
packet palace parade parent parrot patrol pebble pencil people pepper period permit person pickle pillow
planet plenty pocket poetry police policy polish potato powder praise prefer pretty prince profit prompt
proper public puzzle rabbit racket random rarely rather reader really reason recall recent recipe record
reduce reform region relief remote remove rental repair repeat report rescue result retail retire return
reveal review reward rhythm ribbon riddle rocket rubber saddle sailor salary salmon sample scheme school
screen script search season second secret select seller senior series settle shadow shower signal silent
silver simple single sister sketch slight smooth soccer social socket source speech spider spirit splash
spread spring square stable statue steady stereo sticky strain stream street stress strike string stripe
strong studio submit sudden suffer summer summit sunset supply surely survey switch symbol system tablet
tackle talent target temple tender tennis thanks theory thirty thread throat ticket timber tissue toggle
tomato tongue toward travel treaty tunnel turtle twelve twenty unique united unless unlock update useful
valley velvet vendor verify violin virtue vision visual volume voyage wallet walnut wealth weekly weight
window winner winter wisdom wizard wonder wooden worker writer yellow

balance blanket cabinet capital caption captain careful chapter channel chicken classic climate cluster
collect comfort command compass complex concert connect control cooking council counter country courage
cushion curtain dancing delight deliver dentist desktop develop diamond digital dolphin drawing dynamic
eastern economy elegant element evening example explain factory fashion feather federal finance fishing
flutter foreign fortune forward freedom gallery garbage general genuine giraffe glimpse harmony harvest
healthy hearing helpful history holiday horizon however hundred husband imagine improve include initial
insight install instant invoice journal journey justice kitchen landing laundry leather library lecture
limited machine mansion meaning measure message million mineral minimum mission mixture monitor morning
mystery natural network nothing obvious offline outdoor package painter pancake partner passage passion
patient pattern payment penguin pension perfect picture pioneer plastic popular portion premium
present primary private problem process produce product program project promise protein publish pumpkin
purpose quality quarter quickly rainbow reading reality receipt receive recover reflect regular related
release remains replace request respect restore revenue romance routine running sailing satisfy scholar
science section segment serious service session setting several shelter shuffle silence similar sincere
sixteen skating soldier someone speaker special station storage strange stretch student subject success
suggest summary support surface surgeon survive sweater teacher theater thought thunder tonight tourist
traffic trouble typical uniform unknown unusual upgrade utility variety vehicle version village vintage
visible warning weather website wedding welcome western whisper whistle without witness worried writing
]]

-- capitalised words for the Capitals unit
local proper = [[
Alice Anna Adam Alex Amy Ben Bob Carl Clara Dan David Diana Ella Emma Eric Eva Frank Fred Grace Greg Hannah
Harry Helen Henry Ivan Jack Jake James Jane Jill John Julia Kate Karl Kim Laura Leo Lily Lisa Luke Maria Mark
Max Mia Nina Noah Olga Oscar Paul Peter Rosa Ruth Sam Sara Tom Tina Uma Victor Vera Walter Zoe
Paris London Berlin Rome Madrid Lisbon Dublin Oslo Vienna Prague Tokyo Delhi Cairo Lima Quito Sydney Boston
Denver Dallas Austin Seattle Chicago Texas Ohio Utah Idaho Peru Chile Spain Japan Kenya Egypt Italy France
Canada Brazil Mexico Norway Sweden Quebec Toronto Alps Andes Amazon Nile Africa Asia Europe
Monday Tuesday Friday Sunday April June July March May August October
]]

-- for the apostrophe lesson
local contractions = [[
don't can't won't isn't aren't wasn't weren't hasn't haven't didn't doesn't it's that's what's there's
here's he's she's let's we're you're they're we've you've they've we'll you'll they'll I'm I've I'll I'd
]]

local split = function(str)
  return vim.split(str, "%s+", { trimempty = true })
end

return {
  words = split(words),
  proper = split(proper),
  contractions = split(contractions),
}
