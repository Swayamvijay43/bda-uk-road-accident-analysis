package bda.p1;

import java.io.IOException;
import java.util.HashMap;
import java.util.Map;

import org.apache.hadoop.conf.Configured;
import org.apache.hadoop.fs.Path;
import org.apache.hadoop.io.IntWritable;
import org.apache.hadoop.io.LongWritable;
import org.apache.hadoop.io.Text;
import org.apache.hadoop.mapreduce.Job;
import org.apache.hadoop.mapreduce.Mapper;
import org.apache.hadoop.mapreduce.Reducer;
import org.apache.hadoop.mapreduce.lib.input.FileInputFormat;
import org.apache.hadoop.mapreduce.lib.input.KeyValueTextInputFormat;
import org.apache.hadoop.mapreduce.lib.input.MultipleInputs;
import org.apache.hadoop.mapreduce.lib.input.TextInputFormat;
import org.apache.hadoop.mapreduce.lib.output.FileOutputFormat;
import org.apache.hadoop.util.Tool;
import org.apache.hadoop.util.ToolRunner;

/**
 * Job 2: reduce-side join of collisions and casualties on collision_index, then count
 * casualties by severity.
 *
 * Stage A (join): both mappers key records by collision_index and tag them
 *   (C = collision, K = casualty). The reducer pairs every casualty with its
 *   collision and emits "<year>,<collision severity>,<casualty severity>" -> count.
 * Stage B (count): sums stage A output with SumReducer as Combiner and Reducer.
 *
 * Final output lines: year,collision_severity,casualty_severity \t casualties
 *
 * Usage: hadoop jar p1-mapreduce.jar bda.p1.CasualtySeverityJoin <collisions> <casualties> <out>
 *        (stage A output goes to <out>_join)
 */
public class CasualtySeverityJoin extends Configured implements Tool {

    public enum Join { COLLISIONS, CASUALTIES, MATCHED_CASUALTIES, UNMATCHED_CASUALTIES, MALFORMED_ROWS }

    /** collisions.csv: 0 collision_index, 1 year, 6 severity. */
    public static class CollisionMapper extends Mapper<LongWritable, Text, Text, Text> {
        private final Text k = new Text(), v = new Text();

        @Override
        protected void map(LongWritable off, Text line, Context ctx) throws IOException, InterruptedException {
            String[] f = line.toString().split(",", -1);
            if (f.length < 15) {
                ctx.getCounter(Join.MALFORMED_ROWS).increment(1);
                return;
            }
            ctx.getCounter(Join.COLLISIONS).increment(1);
            k.set(f[0]);
            v.set("C," + f[1] + "," + f[6]);
            ctx.write(k, v);
        }
    }

    /** casualties.csv: 0 collision_index, 8 casualty severity. */
    public static class CasualtyMapper extends Mapper<LongWritable, Text, Text, Text> {
        private final Text k = new Text(), v = new Text();

        @Override
        protected void map(LongWritable off, Text line, Context ctx) throws IOException, InterruptedException {
            String[] f = line.toString().split(",", -1);
            if (f.length < 10) {
                ctx.getCounter(Join.MALFORMED_ROWS).increment(1);
                return;
            }
            ctx.getCounter(Join.CASUALTIES).increment(1);
            k.set(f[0]);
            v.set("K," + f[8]);
            ctx.write(k, v);
        }
    }

    public static class JoinReducer extends Reducer<Text, Text, Text, IntWritable> {
        private final Text outKey = new Text();
        private final IntWritable outVal = new IntWritable();

        @Override
        protected void reduce(Text cid, Iterable<Text> values, Context ctx) throws IOException, InterruptedException {
            String collision = null;                       // "year,collisionSeverity"
            Map<String, Integer> casualtiesBySeverity = new HashMap<>();
            for (Text t : values) {
                String s = t.toString();
                if (s.startsWith("C,")) {
                    collision = s.substring(2);
                } else {
                    casualtiesBySeverity.merge(s.substring(2), 1, Integer::sum);
                }
            }
            int n = 0;
            for (int c : casualtiesBySeverity.values()) n += c;
            if (collision == null) {
                ctx.getCounter(Join.UNMATCHED_CASUALTIES).increment(n);
                return;
            }
            ctx.getCounter(Join.MATCHED_CASUALTIES).increment(n);
            for (Map.Entry<String, Integer> e : casualtiesBySeverity.entrySet()) {
                outKey.set(collision + "," + e.getKey());
                outVal.set(e.getValue());
                ctx.write(outKey, outVal);
            }
        }
    }

    /** Stage B mapper: stage A lines are "key \t count". */
    public static class CountMapper extends Mapper<Text, Text, Text, IntWritable> {
        private final IntWritable count = new IntWritable();

        @Override
        protected void map(Text key, Text value, Context ctx) throws IOException, InterruptedException {
            count.set(Integer.parseInt(value.toString().trim()));
            ctx.write(key, count);
        }
    }

    @Override
    public int run(String[] args) throws Exception {
        if (args.length != 3) {
            System.err.println("Usage: CasualtySeverityJoin <collisions> <casualties> <out>");
            return 2;
        }
        Path joined = new Path(args[2] + "_join");
        Path out = new Path(args[2]);

        Job join = Job.getInstance(getConf(), "P1 job2a: join collisions + casualties");
        join.setJarByClass(CasualtySeverityJoin.class);
        MultipleInputs.addInputPath(join, new Path(args[0]), TextInputFormat.class, CollisionMapper.class);
        MultipleInputs.addInputPath(join, new Path(args[1]), TextInputFormat.class, CasualtyMapper.class);
        join.setReducerClass(JoinReducer.class);
        join.setMapOutputKeyClass(Text.class);
        join.setMapOutputValueClass(Text.class);
        join.setOutputKeyClass(Text.class);
        join.setOutputValueClass(IntWritable.class);
        FileOutputFormat.setOutputPath(join, joined);
        if (!join.waitForCompletion(true)) return 1;

        Job count = Job.getInstance(getConf(), "P1 job2b: casualties by severity");
        count.setJarByClass(CasualtySeverityJoin.class);
        count.setInputFormatClass(KeyValueTextInputFormat.class);
        count.setMapperClass(CountMapper.class);
        count.setCombinerClass(SumReducer.class);
        count.setReducerClass(SumReducer.class);
        count.setNumReduceTasks(1);
        count.setOutputKeyClass(Text.class);
        count.setOutputValueClass(IntWritable.class);
        FileInputFormat.addInputPath(count, joined);
        FileOutputFormat.setOutputPath(count, out);
        return count.waitForCompletion(true) ? 0 : 1;
    }

    public static void main(String[] args) throws Exception {
        System.exit(ToolRunner.run(new CasualtySeverityJoin(), args));
    }
}
