// Timings explain the interaction. They are not device measurements.
// Each path is one pen stroke, in a 226 point writing square.
const greeting = '안녕하세요'
const strokes = [
  ['M77 53 C36 58 45 116 82 106 C116 98 107 49 74 53',
   'M137 31 Q134 81 134 128','M136 76 L173 72',
   'M69 130 Q66 165 70 175 Q119 174 159 168'],
  ['M48 50 Q46 74 49 100 Q80 99 111 94',
   'M104 59 L153 55','M105 87 L153 83','M156 29 Q154 77 156 120',
   'M111 127 C63 131 66 190 115 187 C167 184 158 121 105 128'],
  ['M66 48 Q78 51 90 48','M35 76 Q74 69 119 68',
   'M76 94 C29 100 42 161 80 157 C121 155 113 87 73 94',
   'M148 39 Q145 100 147 183','M148 101 L185 97'],
  ['M81 62 Q78 110 30 152','M69 101 L107 143',
   'M94 88 L132 84','M134 49 Q131 94 132 163','M176 34 Q173 112 175 182'],
  ['M111 42 C49 42 48 114 109 114 C172 114 175 35 106 42',
   'M85 126 L84 163','M137 124 L136 161','M32 167 Q108 162 192 160']
]
const starts=[3.65,5.38,7.27,8.92,10.55]
const written=[5.23,7.12,8.77,10.40,12.02]
const confirmed=[6.48,8.35,9.94,11.58,13.35]
const homeEnd=2
const speechStart=homeEnd+.28
const sampleRate=48000
const demoLength=15

function demoTitle(t) {
  if (t<homeEnd) return captions.home
  if (t<starts[0]) return ['まずは韓国語を','聴いてみよう。']
  if (t>=confirmed[4]) return ['안녕하세요','一気に書けた！']
  return captions.writing
}

function drawDemo(t) {
  if (t<homeEnd) {
    homeSample()
    // Brief tap cue over the lesson button.
    const p=(t-homeEnd+.4)/.4
    if (p>0) {
      ctx.save()
      ctx.globalAlpha=1-p
      ctx.beginPath()
      ctx.arc(805,240,12+45*p,0,Math.PI*2)
      ctx.strokeStyle=gold
      ctx.lineWidth=8
      ctx.stroke()
      ctx.restore()
    }
  } else if (t<starts[0]) {
    sample()
    // Draw attention to the speaker during the question, before any ink.
    const elapsed=t-speechStart
    if(elapsed>=0 && elapsed<speechDuration) {
      ctx.save()
      const pulse=Math.sin(elapsed*Math.PI*3)**2
      ctx.beginPath()
      ctx.arc(93,162,38+7*pulse,0,Math.PI*2)
      ctx.strokeStyle=blue
      ctx.globalAlpha=.3+.5*pulse
      ctx.lineWidth=4
      ctx.stroke()
      ctx.restore()
    }
  }
  else if (t<confirmed[4]) writingCloseup(t)
  else sample(true)
}

function answerTiles(cx,y,size,done) {
  const gap=size*.14
  for (let i=0;i<greeting.length;i++) {
    const x=cx+(i-2)*(size+gap)-size/2
    box(x,y,size,size+4,size*.21,i<done?'#dcf8ed':i===done?'#edf5ff':'#f6f9fe',i===done?blue:'#d3e1ed')
    if(i<done) label(greeting[i],x+size/2,y+size/2,size*.69,'#147d63',750,size,'center')
  }
}

function pad(x,y,size,index,active) {
  ctx.save()
  ctx.translate(x,y)
  ctx.scale(size/226,size/226)
  box(0,0,226,226,16,'white',active?blue:'#cadbea')
  ctx.setLineDash([5,5])
  line('M0 113 h226 M113 0 v226','#cddbea',1.5)
  ctx.setLineDash([])
  box(10,10,25,25,13,active?blue:'#eff6ff')
  label(String(index+1),22,22,13,active?'white':navy,700,20,'center')
  ctx.restore()
}

// Cache path lengths for progressive drawing and the pen-tip highlight.
const penPaths=strokes.map(letter=>letter.map(d=>{
  const path=document.createElementNS('http://www.w3.org/2000/svg','path')
  path.setAttribute('d',d)
  return {d,path,length:path.getTotalLength()}
}))
function drawInk(index,t) {
  const paths=penPaths[index]
  const position=(t-starts[index])/(written[index]-starts[index])*paths.length
  for (const [i,{d,path,length}] of paths.entries()) {
    if (position<=i) break
    const fraction=Math.min(1,(position-i)/.90)
    ctx.setLineDash([length*fraction,length+1])
    line(d,'#142238',6.7)
    ctx.setLineDash([])
    if (fraction<1) {
      const {x,y}=path.getPointAtLength(length*fraction)
      box(x-12,y-12,24,24,12,'#ffc52955')
      box(x-6,y-6,12,12,6,gold,'white')
    }
  }
}

// Left and right reuse the same two pads. A letter stays in its pad until
// confirmed, even as the following strokes start on the opposite side.
function writingCloseup(t) {
  const next=starts.filter(s=>s<=t).length-1
  const done=confirmed.filter(s=>s<=t).length
  ctx.fillStyle='#f7faff'
  ctx.fillRect(0,0,960,720)
  answerTiles(480,24,68,done)
  for (let side=0;side<2;side++) {
    const x=41+450*side
    const index=next%2===side?next:next-1
    const filled=index>=done
    const pending=filled && (index<next || t>=written[4]+.82)
    const active=filled && !pending
    const title=pending?'「'+greeting[index]+'」を認識中':active?(index+1)+'文字目を書く':next===4?'':(next+2)+'文字目は'+(side?'右':'左')+'へ'
    if(pending || active) {
      box(x,126,428,68,22,pending?'#ffe29a':blue)
      label(title,x+214,158,33,pending?'#704100':'white',850,364,'center')
    } else {
      label(title,x+214,158,29,'#526b88',700,360,'center')
    }
    pad(x,219,428,side,active)
    if(filled) {
      ctx.save()
      ctx.translate(x,219)
      ctx.scale(428/226,428/226)
      drawInk(index,t)
      ctx.restore()
    }
  }
  label('書き取り画面の拡大イメージ ・ 認識時間は演出です',480,683,21,'#546989',600,880,'center')
}

const speech=new Int16Array(Uint8Array.from(atob('__SPEECH_PCM__'),c=>c.charCodeAt(0)).buffer)
const speechDuration=speech.length/sampleRate
const demoSamples=soundtrack()

// Quiet paper sounds for strokes, a rising note as each tile fills.
function soundtrack() {
  const counts=strokes.map(letter=>letter.length)
  const samples = new Float32Array(sampleRate*demoLength)
  const wave = x => Math.sin(2*Math.PI*x)
  function mix(start,duration,sound) {
    const offset=Math.round(start*sampleRate)
    for(let i=0;i<duration*sampleRate && offset+i<samples.length;i++) {
      const t=i/sampleRate
      const fade=Math.min(1,t*300,(duration-t)*90)
      samples[offset+i]+=fade*sound(t)
    }
  }
  function note(time,pitch,gain,decay) {
    mix(time,decay*6,t=>gain*Math.exp(-t/decay)*(wave(t*pitch)+.22*wave(t*pitch*2.01)))
  }
  note(.12,523.25,.11,.16)
  note(.28,784,.1,.25)
  note(homeEnd-.20,392,.13,.035)
  // The prompt is mono 48 kHz PCM embedded by build.py.
  const offset=Math.round(speechStart*sampleRate)
  if (offset+speech.length>starts[0]*sampleRate) throw Error('Speech overlaps the first stroke')
  for(let i=0;i<speech.length;i++) samples[offset+i]+=speech[i]/32768
  let seed=1
  for(const [i,start] of starts.entries()) {
    const length=(written[i]-start)/counts[i]
    for(let k=0;k<counts[i];k++) {
      let low=0,high=0
      mix(start+k*length,length*.88,t=>{
        seed=(Math.imul(seed,1664525)+1013904223)>>>0
        const noise=seed/2147483648-1
        low+=.07*(noise-low)
        high+=.5*(noise-high)
        return .078*(high-low)*Math.sin(Math.PI*t/(length*.88))*(.85+.15*wave(17*t))
      })
    }
    note(confirmed[i],[523.25,587.33,659.25,784,1046.5][i],.15,.14)
  }
  note(confirmed[4]+.11,1318.51,.12,.25)
  note(confirmed[4]+.24,1567.98,.1,.29)
  return samples
}
