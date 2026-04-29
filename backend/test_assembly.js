require('dotenv').config();
const { AssemblyAI } = require('assemblyai');
const fs = require('fs');

const client = new AssemblyAI({ apiKey: process.env.ASSEMBLYAI_API_KEY });
const FILE_PATH = 'C:\\Users\\USER\\Documents\\Sound Recordings\\testapi.m4a';

async function runTest() {
    try {
        console.log('1. Testing Temporary Token Generation...');
        const token = await client.realtime.createTemporaryToken({ expires_in: 3600 });
        console.log('Token created successfully!');

        console.log('\n2. Testing File Transcription (Offline Audio Test)...');
        console.log('Uploading and transcribing ' + FILE_PATH);
        const audioBuffer = fs.readFileSync(FILE_PATH);
        
        const transcript = await client.transcripts.transcribe({
            audio: audioBuffer
        });

        console.log('\n--- SUCCESS! TRANSCRIPTION RESULT ---');
        console.log(transcript.text);
        console.log('------------------------------------');
    } catch (error) {
        console.error('API Error:', error.message || error);
    }
}

runTest();
