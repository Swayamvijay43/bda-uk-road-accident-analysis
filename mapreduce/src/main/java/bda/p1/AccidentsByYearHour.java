package bda.p1;

import java.io.IOException;

import org.apache.hadoop.conf.Configured;
import org.apache.hadoop.fs.Path;
import org.apache.hadoop.io.IntWritable;
import org.apache.hadoop.io.LongWritable;
import org.apache.hadoop.io.Text;
import org.apache.hadoop.mapreduce.Job;
import org.apache.hadoop.mapreduce.Mapper;
import org.apache.hadoop.mapreduce.Partitioner;
import org.apache.hadoop.mapreduce.lib.input.FileInputFormat;
import org.apache.hadoop.mapreduce.lib.output.FileOutputFormat;
import org.apache.hadoop.util.Tool;
import org.apache.hadoop.util.ToolRunner;

/**
 * Job 1: number of collisions per year and per hour of day.
 *
 * Input: clean collisions.csv (see data/prepare.py), column 1 = year, column 4 = hour.
 * Keys are "Y,2021" or "H,07". A custom Partitioner sends year keys to reducer 0 and
 * hour keys to reducer 1, so part-r-00000 holds years and part-r-00001 holds hours.
 * The sum reducer is reused as the Combiner. Counters record bad and missing rows.
 *
 * Usage: hadoop jar p1-mapreduce.jar bda.p1.AccidentsByYearHour <in> <out>
 */
public class AccidentsByYearHour extends Configured implements Tool {

    public enum Quality { MALFORMED_ROWS, MISSING_HOUR, ROWS_OK }

    public static class YearHourMapper extends Mapper<LongWritable, Text, Text, IntWritable> {
        private static final IntWritable ONE = new IntWritable(1);
        private final Text outKey = new Text();

        @Override
        protected void map(LongWritable offset, Text line, Context ctx) throws IOException, InterruptedException {
            String[] f = line.toString().split(",", -1);
            if (f.length < 15 || f[1].isEmpty()) {
                ctx.getCounter(Quality.MALFORMED_ROWS).increment(1);
                return;
            }
            ctx.getCounter(Quality.ROWS_OK).increment(1);
            outKey.set("Y," + f[1]);
            ctx.write(outKey, ONE);

            int hour;
            try {
                hour = Integer.parseInt(f[4]);
            } catch (NumberFormatException e) {
                hour = -1;
            }
            if (hour < 0 || hour > 23) {
                ctx.getCounter(Quality.MISSING_HOUR).increment(1);
                return;
            }
            outKey.set(String.format("H,%02d", hour));
            ctx.write(outKey, ONE);
        }
    }

    /** Year keys -> partition 0, hour keys -> partition 1. */
    public static class YearHourPartitioner extends Partitioner<Text, IntWritable> {
        @Override
        public int getPartition(Text key, IntWritable value, int numPartitions) {
            if (numPartitions < 2) return 0;
            return key.toString().startsWith("Y,") ? 0 : 1;
        }
    }

    @Override
    public int run(String[] args) throws Exception {
        if (args.length != 2) {
            System.err.println("Usage: AccidentsByYearHour <in> <out>");
            return 2;
        }
        Job job = Job.getInstance(getConf(), "P1 job1: accidents per year and hour");
        job.setJarByClass(AccidentsByYearHour.class);
        job.setMapperClass(YearHourMapper.class);
        job.setCombinerClass(SumReducer.class);
        job.setReducerClass(SumReducer.class);
        job.setPartitionerClass(YearHourPartitioner.class);
        job.setNumReduceTasks(2);
        job.setOutputKeyClass(Text.class);
        job.setOutputValueClass(IntWritable.class);
        FileInputFormat.addInputPath(job, new Path(args[0]));
        FileOutputFormat.setOutputPath(job, new Path(args[1]));
        return job.waitForCompletion(true) ? 0 : 1;
    }

    public static void main(String[] args) throws Exception {
        System.exit(ToolRunner.run(new AccidentsByYearHour(), args));
    }
}
