import { readFileSync, writeFileSync, mkdirSync, mkdtempSync, renameSync, existsSync } from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { createRequire } from 'node:module';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import assert from 'node:assert/strict';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

const [legacyPath, destination, scratch] = process.argv.slice(2);
if (!legacyPath) throw Error('Usage: node --expose-internals tools/extract-legacy.mjs <legacy-git-checkout> [output-file] [scratch-directory]');
const root = path.resolve(legacyPath);
const output = destination ? path.resolve(destination) : fileURLToPath(new URL('../data/game_database.json',import.meta.url));
const work = scratch ? path.resolve(scratch) : tmpdir();
mkdirSync(work,{recursive:true});
mkdirSync(path.dirname(output),{recursive:true});
const sandbox = mkdtempSync(path.join(work, 'modules-'));
writeFileSync(path.join(sandbox,'package.json'),'{"type":"module"}');
const require = createRequire(import.meta.url);
const acorn = require('internal/deps/acorn/acorn/dist/acorn');
const walker = require('internal/deps/acorn/acorn-walk/dist/walk');
const git = (...args) => execFileSync('git',args,{cwd:root,encoding:'utf8'});
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const tracked = git('ls-files','-z').split('\0').filter(Boolean);
const sources = {};
const infos = {};
const runtimeModules = tracked.filter(file=>/^map-[\w-]+\.js$/.test(file));
const astFiles = new Set(runtimeModules);
const moduleRef = name => name+'.js';
const fileFor = relative => path.join(root,relative);

function patternNames(node) {
  if (!node) return [];
  if (node.type==='Identifier') return [node.name];
  if (node.type==='RestElement') return patternNames(node.argument);
  if (node.type==='AssignmentPattern') return patternNames(node.left);
  if (node.type==='ArrayPattern') return node.elements.flatMap(patternNames);
  if (node.type==='ObjectPattern') return node.properties.flatMap(p=>patternNames(p.value??p.argument));
  return [];
}
const loc = node => [node.loc.start.line,node.loc.end.line];
function codeName(node) {
  if (node.type==='FunctionDeclaration'||node.type==='ClassDeclaration'||node.type==='FunctionExpression') return node.id?.name;
  if (node.type==='VariableDeclarator'&&node.id.type==='Identifier') return node.id.name;
  if (node.type==='MethodDefinition'&&!node.computed) return node.key.name??node.key.value;
  return null;
}

for (const file of tracked.filter(file=>/\.(?:js|mjs|cjs|ts|py|css|html|json|ya?ml|sh)$/i.test(file)&&!file.startsWith('dist/'))) {
  const bytes=readFileSync(fileFor(file)),text=bytes.toString('utf8');
  sources[file]={sha256:sha(bytes),bytes:bytes.length,text};
  if (!astFiles.has(file)) continue;
  const ast=acorn.parse(text,{ecmaVersion:'latest',sourceType:'module',locations:true});
  const bindings=[], imports=[], declaredExports=[];
  for(const statement of ast.body){
    if(statement.type==='ImportDeclaration'||statement.source)imports.push(statement.source?.value);
    const decl=statement.declaration??statement;
    if (statement.type==='ExportNamedDeclaration'){
      for(const spec of statement.specifiers)declaredExports.push(spec.exported.name??spec.exported.value);
    }
    if(statement.type==='ExportAllDeclaration')declaredExports.push('*');
    if(decl.type==='VariableDeclaration'){
      for(const entry of decl.declarations)for(const id of patternNames(entry.id)){
        bindings.push({id,kind:decl.kind,lines:loc(entry)});
        if(statement.type==='ExportNamedDeclaration')declaredExports.push(id);
      }
    } else if (['FunctionDeclaration','ClassDeclaration'].includes(decl.type)&&decl.id) {
      bindings.push({id:decl.id.name,kind:decl.type,lines:loc(decl)});
      if(statement.type==='ExportNamedDeclaration')declaredExports.push(decl.id.name);
    }
  }
  infos[file]={imports:[...new Set(imports.filter(Boolean))],exports:[...new Set(declaredExports)],bindings,ast,text};
  writeFileSync(path.join(sandbox,file),text+'\nexport const __legacy_capture__=()=>({'+bindings.map(b=>b.id).join(',')+'});\n');
}

const undefinedValue={$kind:'undefined'};
function serial(value, chain=new Set()) {
  if(value===undefined) return undefinedValue;
  if(typeof value==='number'&&!Number.isFinite(value))return {$kind:'number',value:String(value)};
  if(typeof value==='bigint')return {$kind:'bigint',value:String(value)};
  if(typeof value==='symbol')return {$kind:'symbol',value:String(value)};
  if(typeof value==='function')return {$kind:'function',source:Function.prototype.toString.call(value)};
  if(value===null||typeof value!=='object')return value;
  if(chain.has(value))throw new Error('Unexpected circular gameplay value');
  chain.add(value);
  let out;
  if(Array.isArray(value))out=Array.from(value,v=>serial(v,chain));
  else if(value instanceof ArrayBuffer)out={$kind:'ArrayBuffer',data:Array.from(new Uint8Array(value))};
  else if(ArrayBuffer.isView(value))out={$kind:value.constructor.name,data:Array.from(value,v=>serial(v,chain))};
  else if(value instanceof Map)out={$kind:'Map',entries:[...value].map(([k,v])=>[serial(k,chain),serial(v,chain)])};
  else if(value instanceof Set)out={$kind:'Set',values:[...value].map(x=>serial(x,chain))};
  else if(value instanceof RegExp)out={$kind:'RegExp',source:value.source,flags:value.flags};
  else if(value instanceof Date)out={$kind:'Date',value:value.toISOString()};
  else {
    const props=Object.entries(Object.getOwnPropertyDescriptors(value)).filter(([,d])=>d.enumerable);
    out=Object.fromEntries(props.map(([k,d])=>[k,'value' in d?serial(d.value,chain):{
      $kind:'accessor',get:serial(d.get,chain),set:serial(d.set,chain),
    }]));
    if(value.constructor&&value.constructor!==Object)out={$kind:'instance',class:value.constructor.name,properties:out};
  }
  chain.delete(value);
  return out;
}

const mods={};
const originalBindings={};
const runtimeSymbols={};
const references = {
  'map-loot-catalog.js':{lootItems:{$ref:'#/items_and_progression/itemCatalog'}},
  'map-loot-ui.js':{catalogEntries:{$kind:'Object.values',$ref:'#/items_and_progression/itemCatalog'}},
  'map-equipment-system.js':{
    EquipmentRegistry:{$kind:'indexById',$ref:'#/items_and_progression/equipmentTemplates'},
    equipmentItems:{$kind:'indexById',$ref:'#/items_and_progression/equipmentTemplates'},
    equipmentSets:{$ref:'#/items_and_progression/equipmentSets'},
  },
  'map-zone-spawn-registry.js':{registry:{$ref:'#/runtime_bindings/map-zone-spawn-registry.js/ZoneSpawnRegistry'}},
};

const staticOnly={};
for (const file of runtimeModules) {
  if(file==='map-preview.js'){
    staticOnly[file]={mode:'source_only',reason:'browser bootstrap; source and nested declarations indexed'};
    continue;
  }
  try{
    const mod=await import(pathToFileURL(path.join(sandbox,file)).href);
    mods[file]=mod;
    originalBindings[file]=mod.__legacy_capture__();
    const safe={};
    for(const [name,val] of Object.entries(originalBindings[file])){
      try {safe[name]=references[file]?.[name]??serial(val);}
      catch(error){safe[name]={$kind:'source_reference',module:file,binding:name,reason:error.message};}
    }
    runtimeSymbols[file]=safe;
  }catch (error){
    staticOnly[file]={mode:'source_only',reason:error.message};
  }
}
const M=(n)=>{const m=mods[moduleRef(n)]; assert(m,'Required module unavailable: '+n);return m;};
const B=n=>originalBindings[moduleRef(n)];
const V=(n,key)=>M(n)[key];
const original=(file,name)=>({file,lines:infos[file]?.bindings.find(v=>v.id===name)?.lines??null,binding:name});
const objEntries=value=>Object.entries(value??{});
const asList=value=>Array.isArray(value)?value:value instanceof Map?[...value.values()]:objEntries(value).map(([,v])=>v);
const roleModule=M('map-hero-roles');
const heroSkills=M('map-hero-skills');
const level=M('map-hero-progression');
const mastery=M('map-skill-mastery');
const conditions=M('map-skill-conditions');
const timeline=M('map-action-timeline-runner');
const basic=M('map-basic-strike');
const rage=M('map-rage-awakening');
const backlash=M('map-backlash-rampage');
const moveModule=M('map-hero-movement');
const equipment=M('map-equipment-system');
const equipmentRules=M('map-equipment-rules');
const lootTables=M('map-loot-table-registry');
const loot=M('map-loot');
const lootCatalog=M('map-loot-catalog');
const world=M('map-world');
const worldRegions=M('map-world-regions');
const transit=M('map-transport-routes');
const layoutMod=M('map-layout');
const npcMod=M('map-town-npcs');
const shops=M('map-shop');
const monsterMod=M('map-monsters');
const monsterStats=M('map-monster-stats');
const ai=M('map-monster-ai');
const tiers=M('map-monster-tiers');
const bossMod=M('map-bosses');
const moves=V('map-combat','monsterMoves');
const spawnRegistry=V('map-zone-spawn-registry','ZoneSpawnRegistry');
const tower=M('map-trial-tower');
const collection=M('map-collection-system');
const roles=roleModule.heroRoles;
const classes=roles.map(role=>{
  const baseAttributes=level.startingAttributes(role);
  const profile=level.heroProfile(role,{xp:0,spent:[0,0,0,0,0,0],xpCurveVersion:level.xpCurveVersion,statVersion:level.statLayoutVersion});
  const starter=heroSkills.starterSkillsFor(role).map(skill=>skill.id);
  const chainLength=timeline.basicChainLength(role.id);
  const authoredSequence=B('map-basic-strike').basicCombos[role.id]??null;
  const usesAutomail=role.id==='alchemist';
  function basicStages(target) {
    return Array.from({length:chainLength},(_,side)=>{
      const strike=basic.buildBasicStrike(role,profile,{x:0,y:0},target,0,0,side);
      const contacts=[false,...(strike.followHit==null?[]:[true])].map(follow=>({
        weight:basic.basicStrikeWeight(strike),details:basic.basicContactDetails(strike,follow),
        at:follow?strike.followHit:strike.hitAt,
      }));
      return {step:side+1,strike,contacts,...(authoredSequence?{definition:authoredSequence[side]}:{})};
    });
  }
  const active=heroSkills.skillsFor(role).map(skill=>({
    ...skill,starter:starter.includes(skill.id),conditionApplications:conditions.skillConditions(skill),
    resourceCosts:conditions.skillCosts(skill),comboRules:conditions.skillCombo(skill),
    rankCap:mastery.castSkillCap,initialRank:mastery.masteryState(role.id,skill.id).rank,
    bookTier:heroSkills.skillBookTier(role.id,skill),
    damageCalculation:skill.power>0?{file:'map-hero-skill-combat.js',function:'processHit',multiplierField:'power',hitWeightField:'hitWeights'}:null,
    masteryRanks:Array.from({length:mastery.castSkillCap},(_,i)=> {
      const rank=i+1, scaled=mastery.scaleCast(skill,rank);
      return {rank,fields:scaled,conditionApplications:conditions.skillConditions(scaled),resourceCosts:conditions.skillCosts(scaled)};
    }),
  }));
  const passive=heroSkills.passivesFor(role).map(skill=>{
    const skillMastery=mastery.masteryState(role.id,skill.id);
    return {
    ...skill,academyOnly:heroSkills.academyOnly(role,skill.id),academyGate:skill.innate?null:heroSkills.academyGate(skill.id),
    rankCap:skillMastery.max,initialRank:skillMastery.rank,bookTier:heroSkills.skillBookTier(role.id,skill),
    rankEffects:Array.from({length:skillMastery.max},(_,i)=>({
      rank:i+1,attributes:heroSkills.passiveEffectsFor(role,id=>id===skill.id?i+1:0),
    })),
    };
  });
  return {
    id:role.id,name:role.name,shortName:role.shortName,roleDefinition:role,
    positioning:{distance:role.distance,identity:profile.identity,primary:profile.primary,secondary:profile.secondary,
      damageType:profile.attackType,armor:equipment.armorClasses[role.id],moveFactor:moveModule.classMoveFactors[role.id]},
    weapon:role.reach,baseAttributes,levelOneUnmodifiedProfile:profile,
    basicAttack:{name:role.attack,range:role.range,power:role.power,cooldown:role.cooldown,chainLength,
      comboResetMs:authoredSequence?basic.basicComboResetMs:null,authoredSequence,
      stageScenario:{profile:'levelOneUnmodifiedProfile',startMs:0,origin:{x:0,y:0},target:{x:usesAutomail?role.range:1,y:0},haste:0},
      stages:basicStages({x:usesAutomail?role.range:1,y:0}),
      ...(usesAutomail?{automail:{range:basic.automailRange,stages:basicStages({x:1,y:0})}}:{}),
    },
    activeSkills:active,passiveSkills:passive,
    special:{rage:rage.rageForms[role.id],backlash:backlash.backlashForms[role.id],
      summon:role.id==='taoist'?heroSkills.taoistSummon:role.id==='hexer'?heroSkills.kumanPassive:null},
    originalDefinitions:[
      original('map-hero-roles.js','heroRoles'), original('map-hero-skills.js','skillsFor'),
      original('map-hero-progression.js','heroProfile'),original('map-basic-strike.js','buildBasicStrike'),
    ],
  };
});

const flags=V('map-isometric-tilemap','ZoneFlag');
const tracks=[];
const species=[];
const bosses=[];
const generatedMobIndex={};
const transportKinds=Object.keys(transit.transportModes);
const monsterStatusUsage=[];
const lootProfiles={};
const lootProfileKeys=new Map();
function lootProfile(mob,region){
  const value=lootFor(mob,region),key=JSON.stringify(serial(value));
  if(!lootProfileKeys.has(key)){
    const id='loot-'+(lootProfileKeys.size+1);
    lootProfileKeys.set(key,id);
    lootProfiles[id]=value;
  }
  return {$ref:'#/monsters/loot_profiles/'+lootProfileKeys.get(key)};
}

const classifyAffliction=(source,id,skill,afflictions)=>{
  for (const entry of afflictions??[])monsterStatusUsage.push({source,id,skill,condition:entry});
};
function flagsByRow(region,layout){
  if(!layout.getFlags)return null;
  return Array.from({length:region.height},(_,y)=>{
    const runs=[];
    for(let x=0;x<region.width;x++){
      const flag=layout.getFlags(x,y);
      if(runs.length&&runs.at(-1)[0]===flag)runs.at(-1)[1]++;
      else runs.push([flag,1]);
    }
    return runs;
  });
}
function npcRecords(region,layout) {
  return asList(layout.npcs).map(npc=>{
    const offers=roles.flatMap(role=>{
      const list=shops.shopOffers(npc,region,role.id);
      return list.length?[[role.id,list.map(offer=>offer.item?.id?{...offer,itemId:offer.item.id,item:undefined}:offer)]]:[];
    });
    return {...npc,dialogue:npcMod.townNpcDialogue(npc,region),shopName:shops.shopName(npc),
      ...(offers.length?{shopOffersByRole:Object.fromEntries(offers)}:{})};
  });
}
const identity=(mob,region)=>mob.speciesId??mob.id;
function lootFor(mob,region) {
  const tier=loot.lootRank(mob);
  return {table:tier,
    rates:lootTables.LootTableRegistry.chance(tier,mob.level),
    familyMaterial:lootCatalog.familyMaterial[mob.family],
    collectionTrophy:collection.trophyForMonster(mob,region.id)?.id??null,
    preview:loot.monsterLootPreview(mob,region.id),
    forgingPool:lootTables.forgeLootPool(region.id,tier,undefined,mob.level),
    quantities:loot.lootQuantities(tier,mob.level,mob.type?.worldOrder??mob.worldOrder),
  };
}
function normalizeBoss(region,layout,tier,config,generation) {
  const type=bossMod.coreBossType(region.id,tier,generation);
  assert.equal(type.id,config.id);
  const mob=bossMod.placeWorldBoss(region,layout,{tier,generation,seed:region.seed,readyAt:0});
  const bodyTier=type.worldOrder>1?'world'+type.worldOrder:tiers.MonsterTierConfig[tier].loot;
  const skillRows=(type.moves??[]).map(move=>({...move,definition:moves[move.base]}));
  for (const move of skillRows) classifyAffliction('boss',config.id,move.name,move.definition?.afflictions);
  return {...config,regionId:region.id,tier,bodyTier,level:type.level,type,skills:skillRows,
    stages:[1,2,3].map(phase=>({phase,attributes:monsterStats.monsterBossAttributes(type,type.level,bodyTier,phase)})),
    sampleSpawn:mob?{x:mob.x,y:mob.y,approach:mob.approach}:null,
    loot:lootProfile(mob??{...config,...type,tier,bodyTier,rank:'boss',family:type.family,level:type.level},region),
  };
}
const allMapRegions=[...world.regions,...transit.transportStops];
for(const region of allMapRegions) {
  const layout=layoutMod.createLayout(region);
  const zone=spawnRegistry[region.id];
  const population=zone?monsterMod.createMonsterPopulation(region,layout):null;
  if(zone){
    const bySpecies=Map.groupBy(population.entry,mob=>identity(mob,region));
    for(const definition of [...zone.normal,...zone.elites]){
      const instances=bySpecies.get(definition.id)??[];
      const mob=instances[0];
      const tier=zone.elites.includes(definition)?tiers.MonsterTier.ELITE:tiers.MonsterTier.NORMAL;
      const model=mob??{...definition,tier};
      const skills=mob?.fieldSkills??ai.fieldTechniques(model);
      for (const skill of skills??[])classifyAffliction('field',definition.id,skill.name,skill.afflictions);
      const variants=[...Map.groupBy(instances,item=>item.level)].sort(([a],[b])=>a-b).map(([level,group])=>({
        level,attributes:group[0].attrs,loot:lootProfile(group[0],region),
        instances:group.map(item=>{
          const {attrs,fieldSkills, ...rest}=item;
          return Object.fromEntries(Object.entries(rest).filter(([key,value])=>!(key in definition)||!Object.is(value,definition[key])));
        }),
      }));
      species.push({...definition,regionId:region.id,tier,locomotion:mob?.locomotionType??ai.locomotionType(model),skills,
        attributesBySpawnLevel:variants,attacks:mob?.type?.moves??null});
    }
    generatedMobIndex[region.id]={targets:population.targets,
      species:[...zone.normal,...zone.elites].map(s=>s.id),spawnCount:population.entry.length};
    const mapBoss=zone[tiers.MonsterTier.MAP_BOSS]??zone.localBoss;
    assert(mapBoss,region.id);
    bosses.push(normalizeBoss(region,layout,tiers.MonsterTier.MAP_BOSS,mapBoss,1));
    if(zone[tiers.MonsterTier.REGION_BOSS])
      bosses.push(normalizeBoss(region,layout,tiers.MonsterTier.REGION_BOSS,zone[tiers.MonsterTier.REGION_BOSS],1));
    if(zone[tiers.MonsterTier.WORLD_BOSS]){
      const rotation=V('map-zone-spawn-registry','pantheonWorldBosses');
      for(const [index,config] of rotation.entries())bosses.push(normalizeBoss(region,layout,tiers.MonsterTier.WORLD_BOSS,config,index+1));
    }
  }
  tracks.push({...region,zone:region.core?.zone,
    layout:{sanctuary:layout.sanctuary??null,station:layout.station??null,facilities:layout.facilities??[],
      waypoints:layout.waypoints??[],bossAnchors:layout.bossAnchors??[],regionalSites:layout.regionalSites??[],
      flagsRows:flagsByRow(region,layout)},
    npcs:npcRecords(region,layout),workers:asList(layout.workers),
    vehicleRoutes:transportKinds.flatMap(kind=>transit.vehicleRoutes(region.id,kind)),
  });
  if(tracks.length%25===0)console.log('Regions extracted: '+tracks.length);
}
const trialFloors=Array.from({length:tower.trialFloors},(_,i)=>{
  const floor=i+1,{region,layout,targets,mechanism}=tower.trialArena(floor);
  return {floor,region,targets,mechanism,reward:tower.trialReward(floor),sweepReward:tower.trialSweepReward(floor),flagsRows:flagsByRow(region,layout)};
});
const regional=M('map-region-events');
const npcSystem=M('map-npc-system');
const secretRiftArenas=Array.from({length:level.absoluteMaxHeroLevel},(_,i)=>{
  const {region,layout,targets,...extra}=regional.secretRiftArena(world.explorationMaps[0],i+1,layoutMod.createLayout);
  return {inputLevel:i+1,region,targets,...extra,flagsRows:layout?flagsByRow(region,layout):null};
});

const gear=Object.values(equipment.EquipmentRegistry);
const forgeRecipes=gear.flatMap(item=>{
  if(!item.setTier)return [];
  const recipe=equipment.equipmentBlueprint(item.id,item.setTier);
  if(!recipe)return [];
  const {item:template,...rest}=recipe;
  assert.equal(template.id,item.id);
  return [{itemId:template.id,tier:item.setTier,...rest}];
});

function sourceGroup(regex){
  return Object.fromEntries(Object.keys(runtimeSymbols).filter(name=>regex.test(name)).map(name=>[name,{$ref:'#/runtime_bindings/'+name}]));
}
const sourceIndex=Object.fromEntries(Object.entries(infos).map(([file,{imports,exports,bindings,ast}])=>{
  const nestedBindings=[];
  walker.full(ast,node=>{
    if(!['FunctionDeclaration','FunctionExpression','MethodDefinition'].includes(node.type))return;
    const name=codeName(node);
    if(name&&!bindings.some(binding=>binding.id===name&&binding.lines[0]===node.loc.start.line))
      nestedBindings.push({name,kind:node.type,lines:loc(node)});
  });
  return [file,{imports,exports,bindings,nestedBindings}];
}));
function nestedRules(files,match){
  const rules=[];
  for (const file of files){
    const {ast,text}=infos[file];
    walker.full(ast,node=>{
      const name=codeName(node);
      if(!name||!match.test(name))return;
      const range=loc(node);
      const source=text.slice(node.start,node.end);
      if(!rules.some(r=>r.file===file&&r.name===name&&r.lines[0]===range[0]))rules.push({name,file,lines:range,source});
    });
  }
  return rules;
}
const castEffects=classes.flatMap(role=>role.activeSkills.map(skill=>({
  roleId:role.id,skillId:skill.id,name:skill.name,conditions:skill.conditionApplications,
  fields:Object.fromEntries(Object.entries(V('map-hero-skills','skillsFor')(role.id).find(s=>s.id===skill.id))
    .filter(([key])=>/buff|debuff|burst|curse|marked|ritual|body|condition|dot|leech|heal|regen|cleanse|immun|shield|bloom|backlash|combo|stance|rampage|resist|haste|ward|armor|poison|venom|stun|root|bind|guard|stagger|taunt|slow|sleep|frenzy/i.test(key))),
})));
for(const [key,move] of objEntries(moves))classifyAffliction('monsterMoves',key,move.name,move.afflictions);
const regionUnitCount=Object.values(generatedMobIndex).reduce((sum,v)=>sum+v.spawnCount,0);
const activeCount=classes.reduce((sum,r)=>sum+r.activeSkills.length,0);
const passiveCount=classes.reduce((sum,r)=>sum+r.passiveSkills.length,0);
const counts={
  classes:classes.length,active_skills:activeCount,passive_skills:passiveCount,
  conditions:Object.keys(conditions.conditions).length,
  exploration_maps:world.explorationMaps.length,world_regions:world.regions.length,transit_stop_maps:transit.transportStops.length,
  trial_floors:trialFloors.length,campaign_quests:V('map-campaign','numberedCampaign').length,
  normal_species:species.filter(s=>s.tier===tiers.MonsterTier.NORMAL).length,
  elite_species:species.filter(s=>s.tier===tiers.MonsterTier.ELITE).length,
  map_bosses:bosses.filter(s=>s.tier===tiers.MonsterTier.MAP_BOSS).length,
  campaign_map_bosses:V('map-zone-spawn-registry','bossMapIds').length,
  region_bosses:bosses.filter(s=>s.tier===tiers.MonsterTier.REGION_BOSS).length,
  world_bosses:bosses.filter(s=>s.tier===tiers.MonsterTier.WORLD_BOSS).length,
  deterministic_field_spawns:regionUnitCount,npc_placements:tracks.reduce((sum,r)=>sum+r.npcs.length,0),
  equipment_templates:gear.length,item_catalog_entries:Object.keys(lootCatalog.lootItems).length,forge_recipes:forgeRecipes.length,
  xp_levels:level.absoluteMaxHeroLevel,loot_profiles:Object.keys(lootProfiles).length,
  source_files:Object.keys(sources).length,runtime_modules:runtimeModules.length,
  runtime_modules_evaluated:Object.keys(mods).length,runtime_source_only_modules:Object.keys(staticOnly).length,
};
assert.equal(counts.classes,12);
assert.equal(new Set(classes.map(c=>c.id)).size,12);
assert.equal(new Set(classes.flatMap(c=>[...c.activeSkills,...c.passiveSkills].map(s=>s.id))).size,activeCount+passiveCount);
assert.equal(counts.world_regions,counts.exploration_maps+1);
assert.equal(counts.exploration_maps,worldRegions.worldMapCount);
assert.equal(counts.map_bosses,worldRegions.worldMapCount);
assert.equal(new Set([...species,...bosses].map(s=>s.id)).size,species.length+bosses.length);
assert.equal(species.length,Object.values(spawnRegistry).reduce((sum,s)=>sum+s.normal.length+s.elites.length,0));
assert(species.every(s=>s.attributesBySpawnLevel.length),'Missing field profiles for: '+species.filter(s=>!s.attributesBySpawnLevel.length).map(s=>s.id).join(','));
const mapIds=new Set(tracks.map(r=>r.id));
for(const map of tracks)for(const portal of map.portals??[])assert(mapIds.has(portal.to),map.id+' missing '+portal.to);
for(const map of tracks)if(map.layout.flagsRows)for(const row of map.layout.flagsRows)assert.equal(row.reduce((sum,[,length])=>sum+length,0),map.width);
for(const recipe of forgeRecipes){
  assert(equipment.EquipmentRegistry[recipe.itemId]);
  for(const ingredient of recipe.materials)assert(lootCatalog.lootItems[ingredient.id],ingredient.id);
}

const payload = {
  metadata:{
    project:'萬神紀元：刃與咒',package:JSON.parse(readFileSync(fileFor('package.json'),'utf8')).name,
    sourceCheckout:path.basename(root),commit:git('rev-parse','HEAD').trim(),
    checkoutTrackedDiff:git('status','--porcelain','-uno').trim(),
    sourceScopes:{source_archive:'Tracked authored JS, MJS, CJS, TS, Python, CSS, HTML, JSON, YAML and shell source. Generated dist and binary assets are not source-text records.',
      runtime_bindings:'Values computed from unmodified module logic in an isolated, instrumented copy. Browser bootstrap configuration and any nonserializable binding have exact source and declaration references.',
      generated_records:'Pure functions from the original game generate derived records. Active session/player/save values and random future rolls are not snapshot data.'},
    valuesEncoding:{undefined:undefinedValue,nonFinite:'{$kind:"number",value:"Infinity"|"-Infinity"|"NaN"}',functions:'{$kind:"function",source}',links:'A $ref is a local JSON Pointer from the root. Object.values means JS object values in enumeration order. indexById means index the referenced array by id.',references:'Rows with source_reference use the exact input module recorded in source_archive.'},
    counts,sourceOnly:staticOnly,
  },
  classes,
  debuffs_and_buffs:{
    conditions:Object.entries(conditions.conditions).map(([id,value])=>({id,...value})),
    aliases:B('map-skill-conditions').aliases,controlImmunities:conditions.diminishingImmunityLabels,
    classSkillApplications:castEffects,monsterStatusApplications:monsterStatusUsage,
    buffs:classes.flatMap(role=>role.activeSkills.flatMap(skill=>{
      const fields=Object.fromEntries(Object.entries(skill).filter(([key])=>/buff|lifeShield|mageField|windupBuff|fixedGuard|shareBuffs|ninjaSubstitute|illusion|wallCounter|renew|immunity/i.test(key)));
      return Object.keys(fields).length?[{id:skill.id,roleId:role.id,name:skill.name,fields}]:[];
    })),
    otherBuffSources:{rage:rage.rageForms,backlash:backlash.backlashForms,regional:regional.regionalBlessings,
      consumables:Object.values(lootCatalog.lootItems).filter(item=>item.kind==='consumable'&&(item.buff||item.haste||item.effect))},

    runtimeRules:nestedRules(['map-hero-skill-combat.js','map-combat-mechanics.js','map-battle-talents.js','map-combat.js','map-regional-combat.js'],
      /condition|afflict|immun|dot|buff|stack|strain|backlash|burst|spread|scorch|resonan|execution|consume|frenzy|bless|marked|soul|curse/i),
    runtimeTables:sourceGroup(/^map-(skill-conditions|combat-mechanics|hero-skill-combat|battle-talents|monster-ai|regional-combat|monster-ecology|taoist-followers|rage-awakening|backlash-rampage|regional-events|region-events|dev08)\.js$/),
  },
  monsters:{
    species,bosses,loot_profiles:lootProfiles,byRegion:generatedMobIndex,baseFamilies:monsterMod.monsterFamilies,
    tierRules:tiers.MonsterTierConfig,archetypes:monsterStats.monsterArchetypes,baseMoves:moves,
    templates:{small:runtimeSymbols['map-small-boss-templates.js'],grandAndWorld:runtimeSymbols['map-grand-boss-templates.js']},
    lootTables:runtimeSymbols['map-loot-table-registry.js'],monsterTrophies:collection.monsterTrophies,
    aiAndEcology:sourceGroup(/^map-(monsters|monster-ai|monster-stats|monster-nemesis|monster-tiers|monster-myths|monster-ecology|bosses|boss-behavior|zone-spawn-registry|wilderness-hunt|regional-combat)\.js$/),
    trialEnemiesByFloor:trialFloors.map(f=>({floor:f.floor,mechanism:f.mechanism,targets:f.targets})),
    secretRiftEnemiesByInputLevel:secretRiftArenas.map(({inputLevel,targets})=>({inputLevel,targets})),
    specialEncounterSources:sourceGroup(/^map-(regional-combat|region-events|carriage-system|transport-routes|combat|wilderness-hunt|ancient-heroes|trial-tower)\.js$/),
  },
  maps:{
    zoneFlags:flags,flags_encoding:'Each row is indexed by y. Entries [flagsBitmask, runLength] are expanded in ascending x order.',
    regions:tracks,civilizationBlocks:worldRegions.worldBlocks,legacyBlocks:worldRegions.legacyContentBlocks,
    explorationMapIds:world.explorationMaps.map(r=>r.id),mainTownId:world.mainTown.id,
    trialFloors:trialFloors.map(({targets,...f})=>f),
    secretRiftTemplate:{inputSourceMap:world.explorationMaps[0].id,regionsByLevel:secretRiftArenas.map(({targets,...r})=>r),
      generator:original('map-region-events.js','secretRiftArena')},
    dynamicNpcDefinitions:{blackMarket:npcSystem.blackMarketProfile,stationCarter:npcSystem.carterProfile,
      schedule:original('map-npc-system.js','fieldEventSchedule'),generate:original('map-npc-system.js','createFieldNPC')},
    harborServices:V('map-npc-system','harborServices'),
    mapsAndTravel:sourceGroup(/^map-(world-regions|world|zone-manager|core-zones|layout|transport-layout|transport-routes|carriage-stations|carriage-system|capital|sanctuary|npc-system|town-npcs|town-workers|civilizations|quest-system|campaign|region-events|regional-combat|travel-scrolls|trial-tower|shop|rift-rewards|isometric-tilemap)\.js$/),
  },
  items_and_progression:{
    equipmentSlots:equipment.equipmentSlots,equipmentSlotIds:equipment.EquipmentSlots,
    equipmentRarity:equipment.EquipmentRarity,itemRarity:lootCatalog.rarityInfo,
    armorClasses:equipment.armorClasses,equipmentTiers:equipment.equipmentTiers,equipmentTemplates:gear,equipmentSets:equipment.equipmentSets,
    itemCatalog:lootCatalog.lootItems,forgeRecipes,forgeCores:equipment.forgeCores,
    supplyRecipes:loot.supplyRecipes,exchangeRecipes:V('map-economy','exchangeRecipes'),
    affixes:{labels:equipment.affixLabels,rules:Object.fromEntries(objEntries(runtimeSymbols['map-equipment-system.js']).filter(([key])=>/affix|mythic/i.test(key)))},
    quests:{legacyMain:V('map-quest-system','mainQuests'),numberedCampaign:V('map-campaign','numberedCampaign'),chapters:V('map-campaign','campaignChapters')},
    progressionModules:sourceGroup(/^map-(equipment-system|equipment-sets|equipment-rules|loot|loot-catalog|loot-variants|loot-table-registry|economy|research|academy|skill-mastery|skill-manuals|skill-loadout|universal-tomes|retired-books|adventurer-guild|collection-system|ancient-heroes|expedition|trial-tower|potion[^.]*|storage-capacity|shop|shop-buyback|hero-progression|quest-system|campaign|player-trade|dev08)\.js$/),
  },
  formulas:{
    heroXp:{version:level.xpCurveVersion,defaultLevelCap:level.maxHeroLevel,absoluteMaxLevel:level.absoluteMaxHeroLevel,
      cumulativeAndNext:Array.from({length:level.absoluteMaxHeroLevel},(_,i)=>{
        const current=i+1;
        return {level:current,cumulative:level.heroXpAt(current),nextAtDefaultCap:level.heroXpForNext(current),
          nextAtCap65:level.heroXpForNext(current,65),nextAtCap70:level.heroXpForNext(current,70),
          classicReference:current<=level.maxHeroLevel?level.classicHeroXpAt(current):null};
      })},
    namedRules:nestedRules(['map-basic-strike.js','map-hero-progression.js','map-hero-skill-combat.js','map-combat.js',
      'map-combat-mechanics.js','map-battle-talents.js','map-monster-stats.js','map-monster-tiers.js',
      'map-equipment-system.js','map-equipment-rules.js','map-backlash-rampage.js','map-loot-table-registry.js'],
      /damage|crit|defen|armor|hit|strik|xp|health|heroProfile|heroCombatPower|defens|mana|stat|heal|mitig|limit|poise|pace|chance|level|cooldown|loss|resolve|execute|processHit/i),
    formulaModules:sourceGroup(/^map-(basic-strike|hero-progression|hero-movement|hero-skill-combat|combat-mechanics|monster-stats|monster-tiers|backlash-rampage|battle-talents|skill-mastery|skill-conditions|regional-combat|rage-awakening)\.js$/),
  },
  source_index:sourceIndex,
  runtime_bindings:runtimeSymbols,
  source_archive:sources,
};

const tempOutput=output+'.partial';
const resolvedPayload=serial(payload);
const text='{\n'+Object.entries(resolvedPayload).map(([key,value])=>'  '+JSON.stringify(key)+': '+JSON.stringify(value)).join(',\n')+'\n}';
writeFileSync(tempOutput,text+'\n','utf8');
const check=JSON.parse(readFileSync(tempOutput,'utf8'));
assert.equal(check.classes.length,12);
assert.equal(check.metadata.counts.source_files,Object.keys(check.source_archive).length);
assert.equal(check.monsters.species.length+check.monsters.bosses.length,new Set([...check.monsters.species,...check.monsters.bosses].map(s=>s.id)).size);
for(const [file,item] of Object.entries(check.source_archive))assert.equal(sha(readFileSync(fileFor(file))),item.sha256);
function validatePointers(node){
  if(node===null||typeof node!=='object')return;
  if(typeof node.$ref==='string'&&node.$ref.startsWith('#/')){
    let cursor=check;
    for(const part of node.$ref.slice(2).split('/')){
      assert(cursor&&Object.hasOwn(cursor,part),'Broken data reference: '+node.$ref);
      cursor=cursor[part];
    }
  }
  for(const entry of Object.values(node))validatePointers(entry);
}
validatePointers(check);
renameSync(tempOutput,output);
console.log('萃取職業');
for(const role of check.classes)console.log('  '+role.id+'  '+role.name+'  主動 '+role.activeSkills.length+'  被動 '+role.passiveSkills.length);
console.log(JSON.stringify(counts,null,2));
console.log('sourceOnly',JSON.stringify(staticOnly));
console.log('output',output,Buffer.byteLength(text)+1,'bytes');
