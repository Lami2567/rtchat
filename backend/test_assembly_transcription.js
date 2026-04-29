require('dotenv').config();
const { AssemblyAI } = require('assemblyai');
const fs = require('fs');

const client = new AssemblyAI({ apiKey: process.env.ASSEMBLYAI_API_KEY });
const FILE_PATH = 'C:\\Users\\USER\\Documents\\Sound Recordings\\testapi.m4a';

async function runTest() {
    try {
        console.log('Testing File Transcription with explicit speech_models array...');
        console.log('Uploading and transcribing ' + FILE_PATH);
        const audioBuffer = fs.readFileSync(FILE_PATH);
        
        const transcript = await client.transcripts.transcribe({
            audio: audioBuffer,
            speech_models: ['universal-2']
        });

        console.log('\n--- SUCCESS! TRANSCRIPTION RESULT ---');
        console.log(transcript.text);
        console.log('------------------------------------');
    } catch (error) {
        console.error('API Error:', error.message || error);
    }
}

runTest();
