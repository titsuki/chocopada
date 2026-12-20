// Optional offline MP4 export. The editor itself has no Node dependencies.
const { chromium } = require('playwright-core')
const { spawn } = require('node:child_process')
const { once } = require('node:events')
const { pathToFileURL } = require('node:url')
const path = require('node:path')
const fs = require('node:fs')
const os = require('node:os')
const dist = path.resolve(__dirname,'../dist')
const fps = 30

async function main() {
  const browser=await chromium.launch(process.env.CHROME ? {executablePath:process.env.CHROME} : {channel:'chrome'})
  const temp=fs.mkdtempSync(path.join(os.tmpdir(),'chocopada-'))
  try {
    const page=await browser.newPage()
    await page.goto(pathToFileURL(path.join(dist,'ChocoPada-Studio.html')).href)
    await page.waitForSelector('#demo:enabled')
    const {duration,rate,skip,pcm}=await page.evaluate(async()=>{
      const reader=new FileReader()
      const data=new Promise((resolve,reject)=>{
        reader.onload=()=>resolve(reader.result.split(',')[1])
        reader.onerror=reject
      })
      reader.readAsDataURL(new Blob([demoSamples]))
      return {duration:demoLength,rate:sampleRate,skip:homeEnd,pcm:await data}
    })
    const audio=path.join(temp,'sound.f32')
    fs.writeFileSync(audio,Buffer.from(pcm,'base64'))
    const encoder=spawn('ffmpeg',[
      '-loglevel','error','-y','-f','image2pipe','-framerate',String(fps),'-i','pipe:0',
      '-f','f32le','-ar',String(rate),'-ac','1','-i',audio,
      '-c:v','libx264','-pix_fmt','yuv420p','-crf','16','-c:a','aac','-b:a','128k',
      '-movflags','+faststart',path.join(temp,'demo.mp4')
    ],{stdio:['pipe','inherit','inherit']})
    const finished=once(encoder,'close')
    try {
      for(let frame=0;frame<fps*duration;frame++) {
        const data=await page.evaluate(t=>{
          render(t)
          return canvas.toDataURL('image/jpeg',.99).split(',')[1]
        },frame/fps)
        if(!encoder.stdin.write(Buffer.from(data,'base64'))) await once(encoder.stdin,'drain')
      }
    } finally {
      encoder.stdin.end()
      await finished
    }
    if((await finished)[0]!==0) throw Error('FFmpeg encoding failed')
    const short=spawn('ffmpeg',[
      '-loglevel','error','-y','-ss',String(skip),'-i',path.join(temp,'demo.mp4'),
      '-c:v','libx264','-pix_fmt','yuv420p','-crf','16','-c:a','aac','-b:a','128k',
      '-movflags','+faststart',path.join(temp,'sample.mp4')
    ],{stdio:'inherit'})
    if((await once(short,'close'))[0]!==0) throw Error('Short export failed')
    fs.copyFileSync(path.join(temp,'demo.mp4'),path.join(dist,'home-to-writing.mp4'))
    fs.copyFileSync(path.join(temp,'sample.mp4'),path.join(dist,'sample.mp4'))
  } finally {
    await browser.close()
    fs.rmSync(temp,{recursive:true,force:true})
  }
}
main().catch(error=>{console.error(error);process.exitCode=1})
