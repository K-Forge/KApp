// The drawings of the profile avatars, by piece. Edit here, then run `node render.js` to redo the images.
const SKIN='#c98e6b',SKIN2='#b57a59',HAIR='#2f2231';
const C=(x,y,r,f,e='')=>`<circle cx="${x}" cy="${y}" r="${r}" fill="${f}" ${e}/>`;
const R=(x,y,w,h,f,rx=0,e='')=>`<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${rx}" fill="${f}" ${e}/>`;
const P=(d,f,e='')=>`<path d="${d}" fill="${f}" ${e}/>`;
const L=(d,s,w,e='')=>`<path d="${d}" fill="none" stroke="${s}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round" ${e}/>`;
const T=(x,y,s,f,t,e='')=>`<text x="${x}" y="${y}" font-size="${s}" font-weight="700" fill="${f}" text-anchor="middle" font-family="ui-monospace,monospace" ${e}>${t}</text>`;
const gear=(x,y,r,f)=>{let s='';for(let i=0;i<8;i++)s+=R(x-r*.18,y-r*1.28,r*.36,r*.5,f,1,`transform="rotate(${i*45} ${x} ${y})"`);return s+C(x,y,r,f)+C(x,y,r*.42,'#0003')};
const torso=(c,d)=>P('M22 124c0-27 16-42 38-42s38 15 38 42z',c)+P('M60 82c22 0 38 15 38 42H78c2-20-5-34-18-42z',d);
const head=(o={})=>R(52,66,16,20,SKIN2,7)
 +C(37,52,5.5,SKIN)+C(83,52,5.5,SKIN)
 +P('M37 49c0-16 10-27 23-27s23 11 23 27-10 27-23 27-23-11-23-27z',SKIN)
 +(o.nohair?'':P('M35 50c-2-20 10-32 26-32 15 0 27 10 24 31-3-8-6-12-9-14-8 6-22 8-34 5-3 2-6 5-7 10z',HAIR))
 +`<g class="eye">${C(50,52,3,'#231a2b')}</g><g class="eye">${C(70,52,3,'#231a2b')}</g>`
 +C(44,60,3.5,'#e06a7a','opacity=".35"')+C(76,60,3.5,'#e06a7a','opacity=".35"')
 +L(o.smile||'M52 63q8 7 16 0','#5b2f2a',2.6);
const glasses=c=>L('M41 51a9 8 0 1 0 18 0a9 8 0 1 0-18 0M61 51a9 8 0 1 0 18 0a9 8 0 1 0-18 0M59 50h2M41 49l-4-2M79 49l4-2',c,2.4);
const hands=(y,a=34,b=86)=>C(a,y,7,SKIN)+C(b,y,7,SKIN);
const flag=(x,y,c)=>L(`M${x} ${y}v18`,'#fff',2)+R(x+1,y,14,9,c,1.5);
const pin=(x,y,c)=>P(`M${x} ${y+9}c-6-7-7-10-7-13a7 7 0 0 1 14 0c0 3-1 6-7 13z`,c)+C(x,y-4,2.6,'#fff');
const win=(x,y,w,h,f)=>R(x,y,w,h,f,4)+R(x,y,w,7,'#ffffff33',3)+C(x+5,y+3.5,1.5,'#ff6b6b')+C(x+10,y+3.5,1.5,'#ffd166')+C(x+15,y+3.5,1.5,'#6ee7a8');
const lines=(x,y,list)=>list.map(([dx,dy,w,c])=>R(x+dx,y+dy,w,3,c,1.5)).join('');
const B=(x,y)=>head();
// One base for everyone: same face and same smile. Only clothes (and what goes with them) and background change.
const who=(body,wear='',hold='')=>body+head()+wear+hold;
const hat=(c,d,mark='')=>P('M35 40c1-18 12-27 25-27s24 9 25 27z',c)+R(30,37,60,7,d,3.5)+mark;
// One neckline, one vest and one hand for everybody who needs them.
const crew=band=>P('M50 81h20q-2 10-10 10t-10-10z',SKIN2)+L('M49 82q2 11 11 11t11-11',band,4);
const vest=(c,stripe)=>P('M48 83C37 85 28 97 27 124H57V103z',c)+P('M72 83c11 2 20 14 21 41H63v-21z',c)+(stripe?L('M29 108h28M63 108h28',stripe,4):L('M57 104v20M63 104v20','#0003',1.5));
// d: 1 when the object is to the right of the hand (left hand), -1 when it is to its left.
const arm=(c,x,y,d)=>L(`M${d>0?33:87} 97Q${d>0?20:100} ${y+12} ${x-d*5} ${y+2}`,c,11)+R(x-d*5-6,y-8,12,16,SKIN,6);
const fingers=(x,y,d)=>[-6.6,-1.6,3.4].map(k=>R(d>0?x-7:x-3,y+k,10,4.6,SKIN,2.3,'stroke="#a86b4c" stroke-width=".7"')).join('');
// What is held goes between the palm and the fingers.
const held=(c,object,...hands)=>hands.map(([x,y,d])=>arm(c,x,y,d)).join('')+object+hands.map(h=>fingers(...h)).join('');
const A=[
['Terminó la carrera','Toga, birrete, diploma y fiesta de grado',['#ffd36b','#d9578f'],
 ()=>P('M0 8q30 16 60 0t60 0v7q-30 16-60 0t-60 0z','#ffffff44')+[[14,17,'#522567'],[34,22,'#539392'],[54,15,'#d51a65'],[74,17,'#3e823e'],[94,22,'#522567'],[110,15,'#539392']].map(([x,y,c])=>P(`M${x-5} ${y}h10l-5 10z`,c)).join('')+[[12,48],[108,42],[20,72],[102,70]].map(([x,y])=>T(x,y,13,'#fff','★')).join('')+[[24,40,'#d51a65'],[96,56,'#3e823e'],[8,62,'#539392'],[112,60,'#522567']].map(([x,y,c],i)=>R(x,y,6,4,c,1,`transform="rotate(${i*50} ${x} ${y})"`)).join(''),
 ()=>who(torso('#33203f','#281833')+crew('#d51a65'),
  P('M41 31q19-9 38 0v10q-19-8-38 0z','#33203f')+P('M60 10l34 14-34 14-34-14z','#241630')+C(60,24,2.6,'#ffd36b')+L('M60 24L85 29v13','#ffd36b',2.2)+P('M82 41h6l2 11H80z','#ffd36b'),
  held('#33203f',R(37,92,46,13,'#fff7e6',3)+C(37,98.5,6.5,'#efe3c8')+C(83,98.5,6.5,'#efe3c8')+C(37,98.5,2.5,'#c9b48a')+C(83,98.5,2.5,'#c9b48a')+R(56,91,8,15,'#d51a65',1.5)+P('M57 105l-4 9 5-2 2-6 2 6 5 2-4-9z','#d51a65'),[45,99,1],[75,99,-1]))],
['Sin carrera conocida','Ropa sencilla y fondo liso',['#d9d3df','#a99fb3'],()=>'',()=>who(torso('#6f6479','#5e5468')+L('M47 85q13 12 26 0','#857a90',5))],
['Ingeniería de Sistemas','Gafas, saco con capucha y portátil; servidores y red',['#4fb3b0','#1f4e72'],
 ()=>[8,96].map(x=>R(x,30,17,48,'#13293d',3)+[0,1,2,3].map(k=>R(x+3,34+k*11,11,6,'#2f5573',1.5)+C(x+11,37+k*11,1.4,k%2?'#ffd166':'#6ee7a8')).join('')).join('')+L('M16 30V16h88v14M60 16v8','#bfeff0',2)+[[16,16],[60,16],[104,16]].map(([x,y])=>C(x,y,4,'#fff')).join('')+C(60,26,4,'#6ee7a8'),
 ()=>who(torso('#522567','#43205a')+crew('#7a4392'),glasses('#231a2b'),
  held('#522567',R(34,85,52,27,'#c9ced9',4,'stroke="#8a91a3" stroke-width="1.5"')+T(60,103,12,'#522567','&lt;/&gt;')+P('M29 112h62l-3 5H32z','#8a91a3')+R(53,112,14,2,'#c9ced9',1),[35,99,1],[85,99,-1]))],
['Matemáticas','Gafas, suéter y calculadora; tablero con gráficas',['#3f7a58','#1f4633'],
 ()=>L('M12 76V26M7 66h34','#fff',1.8)+L('M12 72q10-2 14-22t14-26','#ffe58a',2.6)+T(60,17,13,'#fff','y = x²')+T(100,34,19,'#fff','π')+P('M88 70h24V46z','none','stroke="#a9e4ff" stroke-width="2.4"')+T(106,66,8,'#a9e4ff','90°')+T(98,84,12,'#ffb0c8','∑ √'),
 ()=>who(torso('#e0a23a','#c4861f')+crew('#fff1d0'),glasses('#6a3d1c'),
  held('#e0a23a',R(46,84,28,32,'#2c2a35',5)+R(50,88,20,8,'#bff0c9',2)+T(60,94.5,7,'#1f4633','3.14')+[0,1,2].map(r=>[0,1,2].map(c=>R(50+c*7,99+r*5,6,3.8,c==2?'#ff8c42':'#e9e6ef',1)).join('')).join(''),[46,103,1],[74,103,-1]))],
['Ingeniería Industrial','Casco, chaleco y llave; fábrica y banda con cajas',['#ffd08a','#d9702f'],
 ()=>P('M6 82V52l12 8v-8l12 8V46h7v36z','#7a3f26')+R(9,28,6,26,'#7a3f26')+C(15,22,4,'#fff9')+C(21,16,5,'#fff7')+[[9,66],[18,66],[27,66]].map(([x,y])=>R(x,y,7,8,'#ffe58a',1)).join('')+R(86,74,30,6,'#3c3c48',3)+[91,101,111].map(x=>C(x,80,3,'#25252e')).join('')+R(89,63,11,11,'#c99357',2)+R(102,59,12,15,'#b27a40',2)+L('M94.500 63v11M108 59v15','#fff6',1.600)+gear(100,30,12,'#fff')+gear(84,16,7,'#fff'),
 ()=>who(torso('#33506b','#294258')+crew('#4a6d8f')+vest('#ff7a1a','#fff'),
  hat('#ffd21e','#f2b705',R(55,12,10,26,'#ffe566',4)),
  held('#33506b',R(78,88,7,28,'#aeb4c2',3.5)+P('M75 70q-9 10-1 19l5 3h5l5-3q8-9-1-19l-2 1v10l-4.5 3-4.5-3V71z','#e4e7ee','stroke="#6d7486" stroke-width="1.4" stroke-linejoin="round"'),[81,102,-1]))],
['Seguridad y Salud en el Trabajo','Casco y chaleco; señales, extintor y escudo',['#b9e58a','#2f8a4c'],
 ()=>P('M22 18l18 32H4z','#ffd21e','stroke="#3a2d12" stroke-width="2.5" stroke-linejoin="round"')+T(22,46,20,'#3a2d12','!')+R(11,62,13,26,'#d8373f',6)+R(14,55,7,8,'#3c3c48',2)+L('M20 57q10 2 8 14','#3c3c48',2.4)+R(13,70,9,7,'#fff',1)+P('M100 14l17 6v13c0 11-8 18-17 22-9-4-17-11-17-22V20z','#fff')+P('M96 24h8v7h7v8h-7v7h-8v-7h-7v-8h7z','#1f9d55')+R(90,64,26,18,'#1f9d55',3)+T(103,77,11,'#fff','SOS'),
 ()=>who(torso('#2d6f73','#235a5e')+crew('#4a9397')+vest('#d7f23a','#fff'),
  hat('#fff','#dfe6ea',P('M56 17h8v7h7v8h-7v7h-8v-7h-7v-8h7z','#1f9d55')),
  held('#2d6f73',L('M68 93v-5q0-3 3-3h8q3 0 3 3v5','#8d1f26',3.5)+R(60,92,30,22,'#d8373f',5)+P('M72 95h6v5h5v6h-5v5h-6v-5h-5v-6h5z','#fff'),[88,104,-1]))],
['Psicología','Saco, libreta y lápiz; cerebro, corazón y el símbolo Ψ',['#f6b8d2','#7d4fa8'],
 ()=>C(22,36,15,'#fff')+T(22,45,25,'#7d4fa8','Ψ')+R(97,34,6,10,'#e57fa4',3)+P('M81 28c-3-6 2-12 7-11 1-5 8-7 12-4 5-2 11 1 11 6 5 2 6 9 2 12 1 5-5 9-10 7-3 4-10 3-12-1-5 1-10-2-10-9z','#ff9fc0')+L('M87 22q5 0 4 5t-6 4M97 17q-3 5 2 7t7-1M95 30q5-3 8 1t7 0M92 33q2 3 6 2','#b8466f',1.800)+P('M10 62h30v17H24l-8 7v-7h-6z','#fff')+P('M25 76c-9-5-6-12-2-11 1 .4 2 1 2 2 0-1 1-1.6 2-2 4-1 7 6-2 11z','#d51a65')+P('M84 58h30v17h-6v7l-8-7H84z','#fff9')+T(99,70,12,'#7d4fa8','…'),
 ()=>who(torso('#c9748f','#b5607c')+crew('#f7e3ea'),'',
  held('#c9748f',R(37,87,33,28,'#fff7e6',3,'stroke="#8d5bb5" stroke-width="2"')+[42,48,54,60,66].map(x=>L(`M${x-1} 84v7`,'#5b3a78',2)).join('')+L('M44 97h19M44 103h19M44 109h12','#8d5bb5',2),[38,102,1])
  +held('#c9748f',P('M80 88h7v22l-3.500 7-3.500-7z','#ffb12e')+P('M80 110h7l-3.500 7z','#f3d2a8')+C(83.500,116,1.300,'#231a2b')+R(80,83,7,6,'#e8699a',2),[83,100,-1]))],
['Datos e Inteligencia Artificial','Chaqueta y tableta; red neuronal, robot y datos',['#7a6cf5','#171a52'],
 ()=>[[10,22],[10,44],[10,66]].map(a=>[[30,32],[30,56]].map(b=>L(`M${a}L${b}`,'#8fd8ff88',1.3)).join('')).join('')+L('M30 32L46 16M30 56L46 16','#8fd8ff88',1.3)+[[10,22],[10,44],[10,66],[30,32],[30,56],[46,16]].map(([x,y])=>C(x,y,4.5,'#8fffe0')).join('')+L('M99 12v7','#fff',2.4)+C(99,11,3,'#ff8c42')+R(84,19,30,24,'#e9e6ef',8)+R(88,24,22,10,'#14123a',5)+C(94,29,2.600,'#8fffe0')+C(104,29,2.600,'#8fffe0')+R(94,37,10,2.500,'#14123a',1)+R(81,27,3,8,'#e9e6ef',1.500)+R(114,27,3,8,'#e9e6ef',1.500)+[[88,16],[96,26],[104,20],[112,32]].map(([x,h])=>R(x-1,84-h,6,h,'#8fffe0',1.5)).join(''),
 ()=>who(torso('#123a52','#0e2d40')+crew('#2b7396'),'',
  held('#123a52',R(33,84,54,31,'#e9e6ef',6,'stroke="#8a91a3" stroke-width="1.2"')+R(37,88,46,23,'#14123a',2)+[[44,8],[54,13],[64,11],[74,19]].map(([x,h])=>R(x-3,108-h,6,h,'#8fffe0',1)).join('')+L('M41 108h38','#fff8',1),[34,100,1],[86,100,-1]))],
['Desarrollo de software','Audífonos, camiseta y café; editor de código y celular',['#3a3f63','#0f111d'],
 ()=>win(5,28,30,44,'#171b2e')+lines(9,40,[[0,0,12,'#ff5c9a'],[15,0,7,'#a9e4ff'],[4,7,18,'#7dffb0'],[4,14,12,'#ffe58a'],[8,21,14,'#a9e4ff'],[0,26,9,'#ff5c9a']])+R(90,16,25,46,'#e9e6ef',6)+R(93,22,19,34,'#522567',2)+lines(95,26,[[0,0,15,'#fff'],[0,8,15,'#ffffff77'],[0,14,10,'#ffffff77']])+R(97,45,11,7,'#d51a65',2)+T(60,14,12,'#7dffb0','&lt;/&gt;'),
 ()=>who(torso('#3e823e','#316b31')+crew('#dfeee0'),
  L('M34 52c-3-42 55-42 52 0','#ff5c9a',5)+R(28,45,12,19,'#ff5c9a',6)+R(80,45,12,19,'#ff5c9a',6),
  held('#3e823e',L('M73 96c14-2 14 16 0 15','#fff',4.500)+P('M49 89h26l-2 22q-1 5-6 5H57q-5 0-6-5z','#fff')+`<ellipse cx="62" cy="89" rx="13" ry="3.5" fill="#6b3f2a" stroke="#fff" stroke-width="2"/>`+T(63,106,9,'#d51a65','{ }')+L('M57 82q-3-4 0-8M67 82q-3-4 0-8','#fff9',2),[51,102,1]))],
['Marketing','Chaqueta de color y megáfono; valla, me gusta y diana',['#ffa06b','#c4145c'],
 ()=>R(5,30,33,24,'#fff',3)+L('M13 54v24M30 54v24','#fff',3)+T(21.500,40,7,'#d51a65','¡NUEVO!')+T(21.500,50,8,'#ffb12e','★★★')+P('M84 10h32v20h-14l-8 7v-7H84z','#fff')+P('M100 26c-9-5-6-12-2-11 1 .4 2 1 2 2 0-1 1-1.6 2-2 4-1 7 6-2 11z','#d51a65')+C(101,58,15,'#d51a65')+C(101,58,11,'#fff')+C(101,58,7,'#d51a65')+C(101,58,3,'#fff')+L('M101 58L114 45','#33203f',2.600)+P('M101 58l2-7 5 5z','#33203f')+P('M112 47l1-8 4-2-1 7zM112 47l8-1 2-4-7 1z','#ffd21e'),
 ()=>who(torso('#ffd21e','#eab90a')+crew('#522567'),'',
  held('#ffd21e',R(57,101,8,17,'#522567',3)+R(45,91,11,12,'#522567',3)+R(54,90,12,14,'#fff',2)+P('M65 90l22-9v32l-22-9z','#fff')+`<ellipse cx="87" cy="97" rx="4.5" ry="16.5" fill="#522567"/><ellipse cx="87.6" cy="97" rx="2" ry="11" fill="#7d4a96"/>`+L('M95 88l6-4M97 97h7M95 106l6 4','#ffe58a',2.800),[61,111,1]))],
['Negocios Internacionales','Chaqueta y pasaporte; mapa del mundo, rutas y barco',['#a8dbff','#1f5aa8'],
 ()=>C(60,48,52,'#3aa0e8')+P('M16 34c10-14 24-14 28-6 3 7-8 8-10 14s4 10-4 15c-7-2-18-12-14-23zM70 14c14-2 28 6 32 16-6 5-10-2-16 2s-2 12-10 12-12-12-8-18-4-8 2-12zM90 56c8-3 16 2 12 10-4 7-10 12-14 8s-3-15 2-18z','#59c36a')+L('M20 44Q60-6 100 40','#fff',2,'stroke-dasharray="3 5"')+pin(18,44,'#d51a65')+pin(102,40,'#ffb12e')+`<path transform="translate(60 19) rotate(90) scale(1.25) translate(-11.5 -12)" fill="#fff" stroke="#1f5aa8" stroke-width=".8" d="M21 16v-2l-8-5V3.5c0-.8-.7-1.5-1.5-1.5S10 2.7 10 3.5V9l-8 5v2l8-2.500V19l-2 1.500V22l3.500-1 3.500 1v-1.500L13 19v-5.500z"/>`+P('M88 76h30l-5 9H93z','#33203f')+R(92,69,7,7,'#d8373f')+R(100,69,7,7,'#ffb12e')+R(108,69,7,7,'#3e823e')+R(100,62,7,7,'#fff')+L('M84 88q6-4 11 0t11 0 11 0','#fff',1.800)+L('M4 84q6-4 11 0t11 0 11 0','#fff',1.800),
 ()=>who(torso('#243a63','#1c2e50')+P('M48 83l12 24 12-24z','#eef2fb')+crew('#eef2fb')+vest('#31497c'),'',
  held('#243a63',R(47,86,27,31,'#7a2343',4)+C(60.500,99,7.500,'none','stroke="#ffd36b" stroke-width="1.6"')+L('M53 99h15M60.500 91.500q-7 7.500 0 15M60.500 91.500q7 7.500 0 15','#ffd36b',1.100)+L('M54 111h13','#ffd36b',1.800),[48,103,1]))],
['Administración y Gerencia','Chaleco sin corbata y lista; organigrama y metas',['#9be8c0','#1f7a6b'],
 ()=>L('M60 12v8M22 28v-8h76v8M60 20v8','#fff',2.2)+R(49,4,22,10,'#522567',3)+R(11,28,22,11,'#fff',3)+R(87,28,22,11,'#fff',3)+L('M22 39v7','#fff',2.2)+R(12,46,20,10,'#ffffffaa',3)+[[90,14],[99,23],[108,32]].map(([x,h])=>R(x,82-h,7,h,'#fff',1.5)).join('')+L('M89 60l10-8 7 2 11-13M110 41h7v7','#ffd21e',3)+C(20,72,12,'#fff')+C(20,72,7,'#d51a65')+C(20,72,3,'#fff'),
 ()=>who(torso('#f2efe6','#e2ddd0')+crew('#cfc8b6')+vest('#4a3b63'),'',
  held('#f2efe6',R(45,85,30,32,'#b9773f',4)+R(48,90,24,24,'#fff',2)+[95,101,107].map(y=>L(`M52 ${y}l2 2 3.5-4`,'#3e823e',1.800)+R(60,y-1,9,2.600,'#6d6276',1.300)).join('')+R(53,82,14,6,'#6d6276',2.500),[46,103,1],[74,103,-1]))],
['Profesor','Gafas, cárdigan y marcador; pizarra llena de color',['#e9e2f3','#b9a7d6'],
 ()=>R(3,6,114,80,'#a9713f',8)+R(7,10,106,72,'#24473a',5)+T(31,27,11,'#ffe58a','ABC')+T(89,27,9,'#a9e4ff','2+2=4')+L('M13 44q8-12 13 0t13-6','#ff8fb3',3)+C(100,46,9,'none','stroke="#8fd8ff" stroke-width="3"')+P('M90 74l10-18 10 18z','none','stroke="#ffb35c" stroke-width="3"')+L('M13 58h18M13 66h12M13 74h16','#9dffb8',3)+R(44,11,32,4,'#fff6',2),
 ()=>who(torso('#f2efe6','#e2ddd0')+crew('#cfc8b6')+vest('#8a4a34')+C(58,112,1.600,'#f2d7a0')+C(58,119,1.600,'#f2d7a0'),glasses('#231a2b'),
  held('#f2efe6',R(77,82,8,34,'#fff',3,'stroke="#8a91a3" stroke-width="1"')+R(77,75,8,10,'#d51a65',3)+R(77,104,8,4,'#d51a65'),[81,99,-1]))],
['Administrativo','Polo, carné y carpeta; archivador, calendario y reloj',['#ffd9a8','#c77b4a'],
 ()=>R(9,42,25,42,'#8a6a55',3)+[45,58,71].map(y=>R(11,y,21,11,'#a9866d',2)+R(17,y+4,9,3,'#fff',1.5)).join('')+R(84,10,30,28,'#fff',3)+R(84,10,30,8,'#d51a65',3)+[0,1,2].map(r=>[0,1,2,3].map(c=>R(88+c*6.5,22+r*5,4,3,r==1&&c==2?'#d51a65':'#c9b8aa',.5)).join('')).join('')+C(20,22,12,'#fff')+L('M20 15v7l5 4','#c77b4a',2.4),
 ()=>who(torso('#539392','#447c7b')+crew('#eaf4f4'),
  L('M50 84L55 98M70 84L61 98','#d51a65',3)+R(55,96,6,5,'#8a91a3',1.500)+R(47,100,22,16,'#fff',3,'stroke="#d51a65" stroke-width="1.2"')+C(53,106,3,SKIN)+P('M49 113q4-6 8 0z','#539392')+L('M59 106h7M59 111h5','#6d6276',1.800),
  held('#539392',R(74,87,20,28,'#522567',3)+R(72,92,20,23,'#ffd21e',3)+R(75,97,11,3,'#c9930a',1),[90,104,-1]))],
];
module.exports={A,C,R,P,L,SKIN,head,held,who};
